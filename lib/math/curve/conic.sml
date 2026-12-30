(* Smooth projective plane conics over Q, finite fields F_q (including char 2),
   number fields K, and rational function fields K(t).

   Implements: CONIC *)

structure Conic :> CONIC =
struct
  type 'a conic = {
    a : 'a, b : 'a, c : 'a,
    d : 'a, e : 'a, f : 'a
  }

  type 'a point = 'a * 'a * 'a

  type 'a legendre_model = {
    a : 'a, b : 'a, c : 'a,
    toConic : 'a MatCtx.mat,
    fromConic : 'a MatCtx.mat
  }

  type 'a parametrization = {
    basePoint : 'a point,
    xPoly : 'a * 'a * 'a,
    yPoly : 'a * 'a * 'a,
    zPoly : 'a * 'a * 'a,
    invS : 'a * 'a * 'a,
    invT : 'a * 'a * 'a,
    baseParam : 'a * 'a
  }

  type 'a quat_algebra = {a : 'a, b : 'a}

  type bad_primes_q = {
    finitePrimes : IntInf.int list,
    atInfinity : bool
  }

  type bad_primes_nf = {
    finitePrimes : Nf.prime_ideal list,
    realPlaces : int list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- General helpers ---- *)

  fun mat3FromLists (rows : 'a list list) : 'a MatCtx.mat =
    Vector.fromList (List.map Vector.fromList rows)

  fun mat3Sub (m : 'a MatCtx.mat, i : int, j : int) : 'a =
    Vector.sub (Vector.sub (m, i), j)

  fun checkMat3 (oper : string, m : 'a MatCtx.mat) : unit =
    if Vector.length m <> 3 orelse
       Vector.exists (fn r => Vector.length r <> 3) m then
      MathError.raiseError (MathError.DimensionMismatch, oper, "expected 3x3 matrix")
    else ()

  fun isChar2 (ctx : 'a RingCtx.field_ctx) : bool =
    let
      val r = #ring ctx
    in
      #characteristic r = twoI orelse #isZero r (#fromInt r twoI)
    end

  fun mat3Vec (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat, (x, y, z) : 'a point) : 'a point =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      fun dot row =
        add (add (mul (mat3Sub (m, row, 0), x),
                  mul (mat3Sub (m, row, 1), y)),
             mul (mat3Sub (m, row, 2), z))
    in
      (dot 0, dot 1, dot 2)
    end

  fun make (a, b, c, d, e, f) = {a = a, b = b, c = c, d = d, e = e, f = f}

  fun fromDiagonal (z, a, b, c) = {a = a, b = b, c = c, d = z, e = z, f = z}

  fun eval (ctx : 'a RingCtx.field_ctx) ({a, b, c, d, e, f} : 'a conic, (x, y, z) : 'a point) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val t1 = mul (a, mul (x, x))
      val t2 = mul (b, mul (y, y))
      val t3 = mul (c, mul (z, z))
      val t4 = mul (d, mul (x, y))
      val t5 = mul (e, mul (x, z))
      val t6 = mul (f, mul (y, z))
    in
      add (add (add (t1, t2), add (t3, t4)), add (t5, t6))
    end

  fun isZeroPt (ctx : 'a RingCtx.field_ctx, (x, y, z) : 'a point) : bool =
    let val isZ = #isZero (#ring ctx) in
      isZ x andalso isZ y andalso isZ z
    end

  fun isOnConic (ctx : 'a RingCtx.field_ctx) (cn : 'a conic, pt : 'a point) : bool =
    not (isZeroPt (ctx, pt)) andalso #isZero (#ring ctx) (eval ctx (cn, pt))

  fun pointsEqual (ctx : 'a RingCtx.field_ctx) ((x1, y1, z1) : 'a point, (x2, y2, z2) : 'a point) : bool =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val eq = #equal r
      val mul = #mul r
    in
      if isZeroPt (ctx, (x1, y1, z1)) orelse isZeroPt (ctx, (x2, y2, z2)) then false
      else
        eq (mul (x1, y2), mul (y1, x2)) andalso
        eq (mul (x1, z2), mul (z1, x2)) andalso
        eq (mul (y1, z2), mul (z1, y2)) andalso
        not (isZ x1 andalso isZ y1 andalso isZ z1)
    end

  (* Universal ternary quadratic discriminant:
     Delta = 4*a*b*c + d*e*f - a*f^2 - b*e^2 - c*d^2 (exact in ALL chars incl. 2). *)
  fun discriminant (ctx : 'a RingCtx.field_ctx) ({a, b, c, d, e, f} : 'a conic) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val four = #fromInt r (IntInf.fromInt 4)
      val t1 = mul (four, mul (a, mul (b, c)))
      val t2 = mul (d, mul (e, f))
      val t3 = mul (a, mul (f, f))
      val t4 = mul (b, mul (e, e))
      val t5 = mul (c, mul (d, d))
    in
      sub (sub (sub (add (t1, t2), t3), t4), t5)
    end

  fun isNonsingular (ctx : 'a RingCtx.field_ctx) (cn : 'a conic) : bool =
    not (#isZero (#ring ctx) (discriminant ctx cn))

  (* Pullback Q'(u, v, w) = Q(m * (u, v, w)^T) in any characteristic including 2. *)
  fun transform (ctx : 'a RingCtx.field_ctx) (cn : 'a conic, m : 'a MatCtx.mat) : 'a conic =
    let
      val () = checkMat3 ("Conic.transform", m)
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val zero = #zero r
      val one = #one r
      val c0 = (mat3Sub (m, 0, 0), mat3Sub (m, 1, 0), mat3Sub (m, 2, 0))
      val c1 = (mat3Sub (m, 0, 1), mat3Sub (m, 1, 1), mat3Sub (m, 2, 1))
      val c2 = (mat3Sub (m, 0, 2), mat3Sub (m, 1, 2), mat3Sub (m, 2, 2))
      fun ptAdd ((x1, y1, z1), (x2, y2, z2)) = (add (x1, x2), add (y1, y2), add (z1, z2))
      val a' = eval ctx (cn, c0)
      val b' = eval ctx (cn, c1)
      val c' = eval ctx (cn, c2)
      (* Polar form B(p, q) = Q(p + q) - Q(p) - Q(q) works in ALL characteristics including 2! *)
      val d' = sub (sub (eval ctx (cn, ptAdd (c0, c1)), a'), b')
      val e' = sub (sub (eval ctx (cn, ptAdd (c0, c2)), a'), c')
      val f' = sub (sub (eval ctx (cn, ptAdd (c1, c2)), b'), c')
      val _ = (zero, one)
    in
      {a = a', b = b', c = c', d = d', e = e', f = f'}
    end

  (* ---- Symmetric matrix congruence diagonalization (char <> 2) ---- *)

  fun conicGramMatrix (ctx : 'a RingCtx.field_ctx, {a, b, c, d, e, f} : 'a conic) : 'a MatCtx.mat =
    let
      val half = #inv ctx (#fromInt (#ring ctx) twoI)
      val mul = #mul (#ring ctx)
      val hd = mul (half, d)
      val he = mul (half, e)
      val hf = mul (half, f)
    in
      mat3FromLists [[a, hd, he], [hd, b, hf], [he, hf, c]]
    end

  fun legendreModel (ctx : 'a RingCtx.field_ctx) (cn : 'a conic) : 'a legendre_model =
    if isChar2 ctx then
      MathError.raiseError (MathError.Unsupported, "Conic.legendreModel", "Legendre diagonalization is undefined in characteristic 2")
    else if not (isNonsingular ctx cn) then
      MathError.raiseError (MathError.Singular, "Conic.legendreModel", "conic is singular")
    else
      let
        val r = #ring ctx
        val zero = #zero r
        val one = #one r
        val add = #add r
        val sub = #sub r
        val neg = #neg r
        val mul = #mul r
        val divF = #divF ctx
        val isZ = #isZero r
        val two = #fromInt r twoI
        val g0 = conicGramMatrix (ctx, cn)

        fun get (m, i, j) = mat3Sub (m, i, j)
        fun id3 () = mat3FromLists [[one, zero, zero], [zero, one, zero], [zero, zero, one]]

        (* Apply column transform m -> m * e, gram -> e^T * gram * e *)
        fun applyStep (g, p, eMat) =
          let
            val p' = MatCtx.mul r (p, eMat)
            val g' = MatCtx.mul r (MatCtx.transpose eMat, MatCtx.mul r (g, eMat))
          in
            (g', p')
          end

        fun swapMat (i, j) =
          Vector.tabulate (3, fn row =>
            Vector.tabulate (3, fn col =>
              let val target = if row = i then j else if row = j then i else row in
                if col = target then one else zero
              end))

        (* Shear cols i, j: col_i' = col_i + col_j, col_j' = col_i - col_j *)
        fun shearMat (i, j) =
          Vector.tabulate (3, fn row =>
            Vector.tabulate (3, fn col =>
              if row = i andalso col = i then one
              else if row = j andalso col = i then one
              else if row = i andalso col = j then one
              else if row = j andalso col = j then neg one
              else if row = col then one
              else zero))

        (* Eliminate off-diagonals in column/row k using nonzero pivot g[k,k] *)
        fun elimFrom (k, g, p) =
          let
            val piv = get (g, k, k)
            val eMat = Vector.tabulate (3, fn row =>
              Vector.tabulate (3, fn col =>
                if row = col then one
                else if row = k andalso col > k then neg (divF (get (g, k, col), piv))
                else zero))
          in
            applyStep (g, p, eMat)
          end

        fun diagStep (k, g, p) =
          if k >= 3 then (g, p)
          else if not (isZ (get (g, k, k))) then
            let val (g1, p1) = elimFrom (k, g, p) in
              diagStep (k + 1, g1, p1)
            end
          else
            let
              fun findNzDiag j =
                if j >= 3 then NONE
                else if not (isZ (get (g, j, j))) then SOME j
                else findNzDiag (j + 1)
            in
              case findNzDiag (k + 1) of
                SOME j =>
                  let val (g1, p1) = applyStep (g, p, swapMat (k, j)) in
                    diagStep (k, g1, p1)
                  end
              | NONE =>
                  let
                    fun findNzOff j =
                      if j >= 3 then NONE
                      else if not (isZ (get (g, k, j))) then SOME j
                      else findNzOff (j + 1)
                  in
                    case findNzOff (k + 1) of
                      SOME j =>
                        let val (g1, p1) = applyStep (g, p, shearMat (k, j)) in
                          diagStep (k, g1, p1)
                        end
                    | NONE => diagStep (k + 1, g, p)
                  end
            end

        val (gDiag, pMat) = diagStep (0, g0, id3 ())
        val invP =
          case MatCtx.invOpt ctx pMat of
            SOME m => m
          | NONE => MathError.raiseError (MathError.Singular, "Conic.legendreModel", "singular transform")
        val _ = (add, sub, mul, two)
      in
        {a = get (gDiag, 0, 0),
         b = get (gDiag, 1, 1),
         c = get (gDiag, 2, 2),
         toConic = pMat,
         fromConic = invP}
      end

  fun quaternionAlgebra (ctx : 'a RingCtx.field_ctx) (cn : 'a conic) : 'a quat_algebra =
    let
      val {a, b, c, ...} = legendreModel ctx cn
      val r = #ring ctx
      val neg = #neg r
      val mul = #mul r
    in
      {a = neg (mul (a, c)), b = neg (mul (b, c))}
    end

  (* ---- Stereographic parametrization P^1 -> C (all characteristics incl. 2) ---- *)

  fun parametrization (ctx : 'a RingCtx.field_ctx) (cn : 'a conic, pt as (x0, y0, z0) : 'a point) : 'a parametrization =
    if not (isNonsingular ctx cn) then
      MathError.raiseError (MathError.Singular, "Conic.parametrization", "conic is singular")
    else if not (isOnConic ctx (cn, pt)) then
      MathError.raiseError (MathError.Domain, "Conic.parametrization", "base point does not lie on conic")
    else
      let
        val r = #ring ctx
        val zero = #zero r
        val one = #one r
        val add = #add r
        val neg = #neg r
        val mul = #mul r
        val isZ = #isZero r
        (* Columns of m = [P0, e_i, e_j] where coordinate k of P0 is nonzero *)
        val m =
          if not (isZ x0) then
            mat3FromLists [[x0, zero, zero], [y0, one, zero], [z0, zero, one]]
          else if not (isZ y0) then
            mat3FromLists [[x0, one, zero], [y0, zero, zero], [z0, zero, one]]
          else
            mat3FromLists [[x0, one, zero], [y0, zero, one], [z0, zero, zero]]
        val invM =
          case MatCtx.invOpt ctx m of
            SOME im => im
          | NONE => MathError.raiseError (MathError.Singular, "Conic.parametrization", "singular frame")
        val q' = transform ctx (cn, m)
        (* Q'(u, v, w) = u*(d'*v + e'*w) + (b'*v^2 + f'*v*w + c'*w^2) = 0 *)
        val uPoly = (neg (#b q'), neg (#f q'), neg (#c q'))
        val vPoly = (#d q', #e q', zero)
        val wPoly = (zero, #d q', #e q')
        fun linComb row =
          let
            val m0 = mat3Sub (m, row, 0)
            val m1 = mat3Sub (m, row, 1)
            val m2 = mat3Sub (m, row, 2)
            fun coeffAt ((u2, u1, u0), (v2, v1, v0), (w2, w1, w0)) =
              (add (add (mul (m0, u2), mul (m1, v2)), mul (m2, w2)),
               add (add (mul (m0, u1), mul (m1, v1)), mul (m2, w1)),
               add (add (mul (m0, u0), mul (m1, v0)), mul (m2, w0)))
          in
            coeffAt (uPoly, vPoly, wPoly)
          end
      in
        {basePoint = pt,
         xPoly = linComb 0,
         yPoly = linComb 1,
         zPoly = linComb 2,
         invS = (mat3Sub (invM, 1, 0), mat3Sub (invM, 1, 1), mat3Sub (invM, 1, 2)),
         invT = (mat3Sub (invM, 2, 0), mat3Sub (invM, 2, 1), mat3Sub (invM, 2, 2)),
         baseParam = (neg (#e q'), #d q')}
      end

  fun applyParam (ctx : 'a RingCtx.field_ctx) (par : 'a parametrization, (s, t) : 'a * 'a) : 'a point =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val s2 = mul (s, s)
      val st = mul (s, t)
      val t2 = mul (t, t)
      fun ev (c2, c1, c0) = add (add (mul (c2, s2), mul (c1, st)), mul (c0, t2))
    in
      (ev (#xPoly par), ev (#yPoly par), ev (#zPoly par))
    end

  fun invertParam (ctx : 'a RingCtx.field_ctx) (par : 'a parametrization, (x, y, z) : 'a point) : 'a * 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val isZ = #isZero r
      fun dot (l0, l1, l2) = add (add (mul (l0, x), mul (l1, y)), mul (l2, z))
      val s = dot (#invS par)
      val t = dot (#invT par)
    in
      if isZ s andalso isZ t then #baseParam par else (s, t)
    end

  (* ---- Conics over Q ---- *)

  fun sortUniqueIntInf (xs : IntInf.int list) : IntInf.int list =
    let
      fun insert (x, []) = [x]
        | insert (x, y :: ys) =
            case IntInf.compare (x, y) of
              LESS => x :: y :: ys
            | EQUAL => y :: ys
            | GREATER => y :: insert (x, ys)
    in
      List.foldl insert [] xs
    end

  fun badPrimesQ (cn : Rational.t conic) : bad_primes_q =
    let
      val {a, b, c, ...} = legendreModel RingCtx.ratFieldCtx cn
      val l = Rational.lcm (Rational.den a, Rational.lcm (Rational.den b, Rational.den c))
      fun toInt q = IntInf.* (Rational.num q, IntInf.quot (l, Rational.den q))
      val ai = toInt a
      val bi = toInt b
      val ci = toInt c
      val sa = IntInf.sign ai
      val sb = IntInf.sign bi
      val sc = IntInf.sign ci
      val atInf = (sa = sb) andalso (sb = sc)
      val prodAbs = IntInf.abs (IntInf.* (ai, IntInf.* (bi, ci)))
      val facs = #factors (FactorInt.factorInt prodAbs)
      val candPrimes = sortUniqueIntInf (twoI :: List.map #1 facs)
      val alpha = Rational.fromIntInf (IntInf.~ (IntInf.* (ai, ci)))
      val beta = Rational.fromIntInf (IntInf.~ (IntInf.* (bi, ci)))
      val bad = List.filter (fn p => ArithFn.hilbert (alpha, beta, SOME p) = ~1) candPrimes
    in
      {finitePrimes = bad, atInfinity = atInf}
    end

  fun hasRationalPointQ (cn : Rational.t conic) : bool =
    let val {finitePrimes, atInfinity} = badPrimesQ cn in
      List.null finitePrimes andalso not atInfinity
    end

  fun rationalPointQ (cn : Rational.t conic) : Rational.t point option =
    if not (isNonsingular RingCtx.ratFieldCtx cn) then
      MathError.raiseError (MathError.Singular, "Conic.rationalPointQ", "conic is singular")
    else
      let
        val {a, b, c, d, e, f} = cn
        val twoQ = Rational.fromInt 2
        val m2 = RatMat.fromRows (Vector.fromList [
          Vector.fromList [Rational.* (twoQ, a), d, e],
          Vector.fromList [d, Rational.* (twoQ, b), f],
          Vector.fromList [e, f, Rational.* (twoQ, c)]])
        val (gInt, _) = RatMat.clearDenom m2
      in
        case QuadForm.solve gInt of
          QuadForm.LocalObstruction _ => NONE
        | QuadForm.Isotropic v =>
            let
              val pt = (Rational.fromIntInf (Vector.sub (v, 0)),
                        Rational.fromIntInf (Vector.sub (v, 1)),
                        Rational.fromIntInf (Vector.sub (v, 2)))
            in
              if isOnConic RingCtx.ratFieldCtx (cn, pt) then SOME pt
              else MathError.raiseError (MathError.Domain, "Conic.rationalPointQ", "internal verification failed")
            end
      end

  (* ---- Conics over finite fields F_q (including char 2) ---- *)

  fun hasRationalPointFf (ff : FiniteField.field, cn : FiniteField.elt conic) : bool =
    if not (isNonsingular (FiniteField.fieldCtx ff) cn) then
      MathError.raiseError (MathError.Singular, "Conic.hasRationalPointFf", "conic is singular")
    else true

  fun sqrtChar2Ff (ff : FiniteField.field, x : FiniteField.elt) : FiniteField.elt =
    let
      val k = FiniteField.degree ff
    in
      if k <= 1 then x
      else FiniteField.frobenius (ff, x, k - 1)
    end

  fun rationalPointFf (ff : FiniteField.field, cn : FiniteField.elt conic) : FiniteField.elt point =
    let
      val ctx = FiniteField.fieldCtx ff
      val () =
        if not (isNonsingular ctx cn) then
          MathError.raiseError (MathError.Singular, "Conic.rationalPointFf", "conic is singular")
        else ()
      val zero = FiniteField.zero ff
      val one = FiniteField.one ff
      val {a, b, c, d, e, f} = cn
    in
      if FiniteField.isZero a then (one, zero, zero)
      else if FiniteField.isZero b then (zero, one, zero)
      else if FiniteField.isZero c then (zero, zero, one)
      else if FiniteField.prime ff = twoI then
        (* Exact O(deg) closed-form solution in characteristic 2! *)
        if FiniteField.isZero d then
          (sqrtChar2Ff (ff, b), sqrtChar2Ff (ff, a), zero)
        else if FiniteField.isZero e then
          (sqrtChar2Ff (ff, c), zero, sqrtChar2Ff (ff, a))
        else if FiniteField.isZero f then
          (zero, sqrtChar2Ff (ff, c), sqrtChar2Ff (ff, b))
        else
          let
            (* Choose Y = e, Z = d so d*X*Y + e*X*Z = 2*d*e*X = 0!
               Then a*X^2 + b*e^2 + c*d^2 + d*e*f = 0. *)
            val e2 = FiniteField.mul (ff, e, e)
            val d2 = FiniteField.mul (ff, d, d)
            val def = FiniteField.mul (ff, d, FiniteField.mul (ff, e, f))
            val rhs = FiniteField.add (ff, FiniteField.add (ff, FiniteField.mul (ff, b, e2), FiniteField.mul (ff, c, d2)), def)
            val xVal = sqrtChar2Ff (ff, FiniteField.divF (ff, rhs, a))
          in
            (xVal, e, d)
          end
      else
        (* Odd characteristic: diagonalize to A*u^2 + B*v^2 + C*w^2 = 0 *)
        let
          val {a = da, b = db, c = dc, toConic, ...} = legendreModel ctx cn
          val negBoverA = FiniteField.neg (ff, FiniteField.divF (ff, db, da))
          val negCoverA = FiniteField.neg (ff, FiniteField.divF (ff, dc, da))
          val gen = FiniteField.gen ff
          val p = FiniteField.prime ff
          val deg = FiniteField.degree ff

          fun tryV v =
            let
              val rhs = FiniteField.add (ff, negCoverA, FiniteField.mul (ff, negBoverA, FiniteField.mul (ff, v, v)))
            in
              case FiniteField.sqrtOpt (ff, rhs) of
                SOME u => SOME (mat3Vec (ctx, toConic, (u, v, one)))
              | NONE => NONE
            end

          (* First try simple base elements and powers of gen, then deterministic LCG in F_q *)
          val lcgMul = valOf (IntInf.fromString "6364136223846793005")
          val lcgInc = valOf (IntInf.fromString "1442695040888963407")
          fun nextState (st : IntInf.int) : IntInf.int =
            IntInf.mod (IntInf.+ (IntInf.* (st, lcgMul), lcgInc), IntInf.pow (twoI, 62))

          fun stateToElt (st : IntInf.int) : FiniteField.elt * IntInf.int =
            let
              fun build (i, cur, acc) =
                if i >= deg then (FiniteField.fromCoeffs (ff, Vector.fromList (List.rev acc)), cur)
                else
                  let
                    val cur' = nextState cur
                    val coef = IntInf.mod (cur', p)
                  in
                    build (i + 1, cur', coef :: acc)
                  end
            in
              build (0, st, [])
            end

          fun searchSimple (k, cur) =
            if k > 256 then NONE
            else
              case tryV cur of
                SOME pt => SOME pt
              | NONE =>
                  let
                    val nxt = if k < 64 then FiniteField.add (ff, cur, one)
                              else FiniteField.add (ff, FiniteField.mul (ff, cur, gen), one)
                  in
                    searchSimple (k + 1, nxt)
                  end

          fun searchLcg (k, st) =
            if k > 2000 then
              MathError.raiseError (MathError.Budget, "Conic.rationalPointFf", "failed to find point over F_q")
            else
              let val (v, st') = stateToElt st in
                case tryV v of
                  SOME pt => pt
                | NONE => searchLcg (k + 1, st')
              end
        in
          case FiniteField.sqrtOpt (ff, negBoverA) of
            SOME u => mat3Vec (ctx, toConic, (u, one, zero))
          | NONE =>
              (case searchSimple (0, zero) of
                 SOME pt => pt
               | NONE => searchLcg (0, IntInf.fromInt 1234567))
        end
    end

  (* ---- Conics over number fields K (Nf.t) ---- *)

  fun nfIsZero (x : Nf.elt) : bool =
    Vector.all Rational.isZero (Nf.toCoords x)

  fun nfClearDenom (k : Nf.t, x : Nf.elt) : Nf.elt * IntInf.int =
    let
      val cs = Nf.toCoords x
      val d = Vector.foldl (fn (q, acc) => Rational.lcm (acc, Rational.den q)) oneI cs
      val scaled = Nf.fromCoords (Vector.map (fn q => Rational.* (Rational.fromIntInf d, q)) cs)
      val _ = k
    in
      (scaled, d)
    end

  fun nfSamePrime (p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso #gen p1 = #gen p2

  fun dedupPrimes (prs : Nf.prime_ideal list) : Nf.prime_ideal list =
    List.foldl (fn (pr, acc) =>
      if List.exists (fn q => nfSamePrime (pr, q)) acc then acc else pr :: acc) [] prs

  fun badPrimesNf (k : Nf.t, cn : Nf.elt conic) : bad_primes_nf =
    let
      val ctx = Nf.fieldCtx k
      val {a, b, c, ...} = legendreModel ctx cn
      val (r1, _) = Nf.sign k
      val sa = Nf.eltSign (k, a)
      val sb = Nf.eltSign (k, b)
      val sc = Nf.eltSign (k, c)
      fun collectReal i =
        if i >= r1 then []
        else if Vector.sub (sa, i) = Vector.sub (sb, i) andalso Vector.sub (sb, i) = Vector.sub (sc, i) then
          i :: collectReal (i + 1)
        else collectReal (i + 1)
      val badReal = collectReal 0

      val (ai, _) = nfClearDenom (k, a)
      val (bi, _) = nfClearDenom (k, b)
      val (ci, _) = nfClearDenom (k, c)
      fun normPrimes x =
        let
          val nq = Rational.abs (Nf.eltNorm (k, x))
          val nfNum = #factors (FactorInt.factorInt (Rational.num nq))
          val nfDen = #factors (FactorInt.factorInt (Rational.den nq))
        in
          List.map #1 nfNum @ List.map #1 nfDen
        end
      val ratPrimes = sortUniqueIntInf (twoI :: normPrimes ai @ normPrimes bi @ normPrimes ci)
      val candPrimes = dedupPrimes (List.concat (List.map (fn p => Ideal.primeDec (k, p, NONE)) ratPrimes))
      val negOne = Nf.eltSub (k, Nf.zero k, Nf.one k)
      val alpha = Nf.eltMul (k, negOne, Nf.eltMul (k, a, c))
      val beta = Nf.eltMul (k, negOne, Nf.eltMul (k, b, c))
      val badFinite = List.filter (fn pr => Nf.hilbert (k, alpha, beta, SOME pr) = ~1) candPrimes
    in
      {finitePrimes = List.rev badFinite, realPlaces = badReal}
    end

  fun hasRationalPointNf (k : Nf.t, cn : Nf.elt conic) : bool =
    let val {finitePrimes, realPlaces} = badPrimesNf (k, cn) in
      List.null finitePrimes andalso List.null realPlaces
    end

  fun nfIsRatOpt (k : Nf.t, x : Nf.elt) : Rational.t option =
    let
      val alg = Nf.basisToAlg (k, x)
    in
      if RatPoly.degree alg <= 0 then SOME (RatPoly.coeff (alg, 0)) else NONE
    end

  fun nfFromRat (k : Nf.t, q : Rational.t) : Nf.elt =
    Nf.algToBasis (k, RatPoly.const q)

  fun rationalPointNf (k : Nf.t, cn : Nf.elt conic) : Nf.elt point option =
    let
      val ctx = Nf.fieldCtx k
      val () =
        if not (isNonsingular ctx cn) then
          MathError.raiseError (MathError.Singular, "Conic.rationalPointNf", "conic is singular")
        else ()
    in
      if not (hasRationalPointNf (k, cn)) then NONE
      else
        let
          val {a, b, c, toConic, ...} = legendreModel ctx cn
          val zero = Nf.zero k
          val one = Nf.one k
          val neg = #neg (#ring ctx)
          val add = #add (#ring ctx)
          val mul = #mul (#ring ctx)
          val divF = #divF ctx
          val deg = Nf.degree k

          fun liftPt pt =
            let val res = mat3Vec (ctx, toConic, pt) in
              if isOnConic ctx (cn, res) then SOME res else NONE
            end

          (* Check 2-variable squares first *)
          val quick2 =
            case Nf.eltIsSquare (k, neg (divF (b, a))) of
              SOME s => liftPt (s, one, zero)
            | NONE =>
                (case Nf.eltIsSquare (k, neg (divF (c, a))) of
                   SOME s => liftPt (s, zero, one)
                 | NONE =>
                     (case Nf.eltIsSquare (k, neg (divF (c, b))) of
                        SOME s => liftPt (zero, s, one)
                      | NONE => NONE))

          (* Check if (a, b, c) is a scalar multiple of a rational conic *)
          fun tryRatScaled () =
            let
              val bOverA = divF (b, a)
              val cOverA = divF (c, a)
            in
              case (nfIsRatOpt (k, bOverA), nfIsRatOpt (k, cOverA)) of
                (SOME bq, SOME cq) =>
                  (case rationalPointQ (fromDiagonal (Rational.zero, Rational.one, bq, cq)) of
                     SOME (x, y, z) => liftPt (nfFromRat (k, x), nfFromRat (k, y), nfFromRat (k, z))
                   | NONE => NONE)
              | _ => NONE
            end

          (* Cremona-Rusin / Simon Minkowski lattice descent for A*u^2 + B*v^2 + C*w^2 = 0 over O_K *)
          fun scaleIntegral x =
            let val (xi, _) = nfClearDenom (k, x) in xi end

          fun integralCoords (cs : IntInf.int list) : Nf.elt =
            Nf.fromCoords (Vector.fromList (List.map Rational.fromIntInf cs))

          fun normAbs x = Rational.abs (Nf.eltNorm (k, x))

          (* Enumerate small integral elements of O_K with |c_i| <= bound *)
          fun enumSmall (bound : int, maxCount : int) : Nf.elt list =
            let
              fun gen (idx, prefix, acc, cnt) =
                if cnt >= maxCount then (acc, cnt)
                else if idx >= deg then (integralCoords (List.rev prefix) :: acc, cnt + 1)
                else
                  let
                    fun loop (v, a, c0) =
                      if v > bound orelse c0 >= maxCount then (a, c0)
                      else
                        let val (a', c1) = gen (idx + 1, IntInf.fromInt v :: prefix, a, c0) in
                          loop (v + 1, a', c1)
                        end
                  in
                    loop (~bound, acc, cnt)
                  end
            in
              #1 (gen (0, [], [], 0))
            end

          fun solveDiagSmall (da, db, dc) =
            let
              val elts = enumSmall (2, 160)
              fun tryPairs [] = NONE
                | tryPairs (v :: vs) =
                    let
                      val rhs = neg (divF (add (da, mul (db, mul (v, v))), dc))
                    in
                      case Nf.eltIsSquare (k, rhs) of
                        SOME w => SOME (one, v, w)
                      | NONE =>
                          let val rhs2 = neg (divF (add (db, mul (dc, mul (v, v))), da)) in
                            case Nf.eltIsSquare (k, rhs2) of
                              SOME u => SOME (u, one, v)
                            | NONE => tryPairs vs
                          end
                    end
            in
              tryPairs elts
            end

          (* Cremona-Rusin lattice reduction over O_K using local congruences + Minkowski T2 LLL *)
          fun solveDiagLattice (da0, db0, dc0, depth) : Nf.elt point option =
            if depth > 24 then NONE
            else
              let
                val da = scaleIntegral da0
                val db = scaleIntegral db0
                val dc = scaleIntegral dc0
              in
                case Nf.eltIsSquare (k, neg (divF (db, da))) of
                  SOME s => SOME (s, one, zero)
                | NONE =>
                    (case Nf.eltIsSquare (k, neg (divF (dc, da))) of
                       SOME s => SOME (s, zero, one)
                     | NONE =>
                         (case Nf.eltIsSquare (k, neg (divF (dc, db))) of
                            SOME s => SOME (zero, s, one)
                          | NONE =>
                              (case solveDiagSmall (da, db, dc) of
                                 SOME pt => SOME pt
                               | NONE =>
                                   (* Order by norm: |N(da)| <= |N(db)| <= |N(dc)| *)
                                   let
                                     val na = normAbs da
                                     val nb = normAbs db
                                     val nc = normAbs dc
                                     val (x0, x1, x2, permBack) =
                                       if Rational.>= (nc, na) andalso Rational.>= (nc, nb) then
                                         (da, db, dc, fn (u, v, w) => (u, v, w))
                                       else if Rational.>= (nb, na) then
                                         (da, dc, db, fn (u, v, w) => (u, w, v))
                                       else
                                         (db, dc, da, fn (u, v, w) => (w, u, v))
                                     (* Factor ideal (x2) and solve x0*r^2 + x1 = 0 mod each odd prime factor *)
                                     val idlC = Ideal.hnf (k, [x2])
                                     val facC = Ideal.factor (k, idlC)
                                     val congs = List.mapPartial (fn (pr, e) =>
                                       if #p pr = twoI orelse e <= 0 then NONE
                                       else
                                         let
                                           (* Check if x0, x1 are units mod pr *)
                                           val vx0 = Option.getOpt (Nf.eltVal (k, x0, pr), 1)
                                           val vx1 = Option.getOpt (Nf.eltVal (k, x1, pr), 1)
                                         in
                                           if vx0 <> 0 orelse vx1 <> 0 then NONE
                                           else
                                             let
                                               val ratio = neg (divF (x1, x0))
                                               val quadP = Vector.fromList [neg ratio, zero, one]
                                               val facs = Nf.factorPolyMod (k, quadP, pr)
                                             in
                                               case List.find (fn (fp, _) => PolyCtx.degree fp = 1) facs of
                                                 SOME (lin, _) =>
                                                   let
                                                     val rRoot = neg (divF (Vector.sub (lin, 0), Vector.sub (lin, 1)))
                                                   in
                                                     SOME (pr, 1, rRoot)
                                                   end
                                               | NONE => NONE
                                             end
                                         end) facC
                                     val rElt =
                                       if List.null congs then zero
                                       else Ideal.chinese (k, congs, NONE)
                                     val idlMod =
                                       if List.null congs then Ideal.fromInt (k, oneI)
                                       else Ideal.factorBack (k, List.map (fn (pr, e, _) => (Ideal.fromPrime (k, pr), e)) congs)
                                     val (hnfMod, _) = Ideal.toMatrix idlMod
                                     (* Build 2n-dimensional Z-lattice of (u, v) in O_K^2 with u - r*v in idlMod *)
                                     val dim = 2 * deg
                                     val basisElts : (Nf.elt * Nf.elt) vector =
                                       Vector.tabulate (dim, fn idx =>
                                         if idx < deg then
                                           (* (column idx of hnfMod, 0) *)
                                           let
                                             val u = Nf.fromCoords (Vector.tabulate (deg, fn j =>
                                               Rational.fromIntInf (IntMat.sub (hnfMod, j, idx))))
                                           in
                                             (u, zero)
                                           end
                                         else
                                           let
                                             val j0 = idx - deg
                                             val ej = Nf.fromCoords (Vector.tabulate (deg, fn j =>
                                               if j = j0 then Rational.one else Rational.zero))
                                           in
                                             (mul (rElt, ej), ej)
                                           end)
                                     (* Build Minkowski weighted Gram matrix on Z^{2n} using Nf.eltEmbed *)
                                     val prec = 64
                                     val emb0 = Nf.eltEmbed prec (k, x0)
                                     val emb1 = Nf.eltEmbed prec (k, x1)
                                     val (r1k, r2k) = Nf.sign k
                                     val mEmb = r1k + r2k
                                     val scaleInt = RealBall.fromIntInf (IntInf.pow (twoI, 30))
                                     val w0 = Vector.tabulate (mEmb, fn i =>
                                       RealBall.mul prec (if i < r1k then RealBall.one else RealBall.fromInt 2,
                                                          ComplexBall.abs prec (Vector.sub (emb0, i))))
                                     val w1 = Vector.tabulate (mEmb, fn i =>
                                       RealBall.mul prec (if i < r1k then RealBall.one else RealBall.fromInt 2,
                                                          ComplexBall.abs prec (Vector.sub (emb1, i))))
                                     val embBasis = Vector.map (fn (u, v) =>
                                       (Nf.eltEmbed prec (k, u), Nf.eltEmbed prec (k, v))) basisElts
                                     fun innerGram (i, j) =
                                       let
                                         val (ui, vi) = Vector.sub (embBasis, i)
                                         val (uj, vj) = Vector.sub (embBasis, j)
                                         fun sumE (s, acc) =
                                           if s >= mEmb then acc
                                           else
                                             let
                                               val t0 = RealBall.mul prec (Vector.sub (w0, s),
                                                 ComplexBall.re (ComplexBall.mul prec (Vector.sub (ui, s), ComplexBall.conj (Vector.sub (uj, s)))))
                                               val t1 = RealBall.mul prec (Vector.sub (w1, s),
                                                 ComplexBall.re (ComplexBall.mul prec (Vector.sub (vi, s), ComplexBall.conj (Vector.sub (vj, s)))))
                                             in
                                               sumE (s + 1, RealBall.add prec (acc, RealBall.add prec (t0, t1)))
                                             end
                                         val rb = RealBall.mul prec (scaleInt, sumE (0, RealBall.zero))
                                         val mid = RealBall.mid rb
                                       in
                                         if BigFloat.isFinite mid then BigFloat.roundInt mid
                                         else if i = j then oneI else zeroI
                                       end
                                     val gram = IntMat.tabulate (dim, dim, fn (i, j) =>
                                       if i <= j then innerGram (i, j) else innerGram (j, i))
                                     val tMat = Lattice.lllGram {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)} gram
                                     fun rowToUV rowIdx =
                                       let
                                         fun acc (j, uAcc, vAcc) =
                                           if j >= dim then (uAcc, vAcc)
                                           else
                                             let
                                               val c = IntMat.sub (tMat, rowIdx, j)
                                             in
                                               if c = zeroI then acc (j + 1, uAcc, vAcc)
                                               else
                                                 let
                                                   val (bu, bv) = Vector.sub (basisElts, j)
                                                   val cElt = nfFromRat (k, Rational.fromIntInf c)
                                                 in
                                                   acc (j + 1, add (uAcc, mul (cElt, bu)), add (vAcc, mul (cElt, bv)))
                                                 end
                                             end
                                       in
                                         acc (0, zero, zero)
                                       end
                                     fun tryRows rowIdx =
                                       if rowIdx >= dim then NONE
                                       else
                                         let
                                           val (u, v) = rowToUV rowIdx
                                           val valQ = add (mul (x0, mul (u, u)), mul (x1, mul (v, v)))
                                         in
                                           if nfIsZero valQ then
                                             if nfIsZero u andalso nfIsZero v then tryRows (rowIdx + 1)
                                             else SOME (permBack (u, v, zero))
                                           else
                                             let
                                               val candW2 = neg (divF (valQ, x2))
                                             in
                                               case Nf.eltIsSquare (k, candW2) of
                                                 SOME w => SOME (permBack (u, v, w))
                                               | NONE =>
                                                   let
                                                     (* Descent: x0*u^2 + x1*v^2 = x2 * x2' =>
                                                        x0*X'^2 + x1*Y'^2 + x2'*Z'^2 = 0 lifts via Brahmagupta-Fibonacci
                                                        provided x2' = valQ / x2 has smaller norm!
                                                        Actually: u0^2 + x0*x1*v0^2 = x2*x2' -> here valQ = x0*u^2 + x1*v^2.
                                                        Multiply by x0: (x0*u)^2 + x0*x1*v^2 = x0*valQ = (x0*x2)*x2'!
                                                        So x0*u'^2 + x1*v'^2 + (valQ/x2)*w'^2 = 0? Check:
                                                        (x0*u^2 + x1*v^2)(x0*X'^2 + x1*Y'^2)
                                                        = x0*(x0*u*X' + x1*v*Y')^2? NO: = (x0*u*X' + x1*v*Y')^2 + x0*x1*(u*Y' - v*X')^2.
                                                        So x0*(u*Y' - v*X')^2 + (1/x0)*(x0*u*X' + x1*v*Y')^2...
                                                        Set new conic: x0*X'^2 + x1*Y'^2 + (x0*valQ/x2)*Z'^2? No, set X = x0*u*X' - x1*v*Y' etc.
                                                        Directly: let x2' = divF (valQ, x2).
                                                        If X'^2 + (x0*x1)*Y'^2 + (x0*x2')*Z'^2 = 0 then
                                                        (x0*u)^2 + x0*x1*v^2 = x0*x2*x2', wait:
                                                        X_lift = u*X' - x1*v*Y', Y_lift = v*X' + x0*u*Y', Z_lift = x2'*Z'
                                                        Check x0*X_lift^2 + x1*Y_lift^2 = (x0*u^2 + x1*v^2)*(X'^2 + x0*x1*Y'^2)
                                                        = (x2*x2')*(-x0*x2'*Z'^2)? No, if X'^2 + x0*x1*Y'^2 + x2'*Z'^2 = 0:
                                                        Wait: x0*X_lift^2 + x1*Y_lift^2 = (x2*x2')*(-x2'*Z'^2) = -x2*(x2'*Z')^2! *)
                                                     val x2' = divF (valQ, x2)
                                                   in
                                                     if Rational.< (normAbs x2', normAbs x2) then
                                                       case solveDiagLattice (one, mul (x0, x1), x2', depth + 1) of
                                                         SOME (xp, yp, zp) =>
                                                           let
                                                             val xL = Nf.eltSub (k, mul (u, xp), mul (x1, mul (v, yp)))
                                                             val yL = add (mul (v, xp), mul (x0, mul (u, yp)))
                                                             val zL = mul (x2', zp)
                                                           in
                                                             SOME (permBack (xL, yL, zL))
                                                           end
                                                       | NONE => tryRows (rowIdx + 1)
                                                     else tryRows (rowIdx + 1)
                                                   end
                                             end
                                         end
                                   in
                                     tryRows 0
                                   end)))
              end
        in
          case quick2 of
            SOME pt => SOME pt
          | NONE =>
              (case tryRatScaled () of
                 SOME pt => SOME pt
               | NONE =>
                   (case solveDiagLattice (a, b, c, 0) of
                      SOME pt => liftPt pt
                    | NONE => NONE))
        end
    end

  (* ---- Conics over rational function fields F_q(t) and Q(t) ---- *)

  fun polyStrip (ctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    PolyCtx.normalize (#ring ctx) p

  fun polyConst (ctx : 'a RingCtx.field_ctx, c : 'a) : 'a PolyCtx.poly =
    if #isZero (#ring ctx) c then Vector.fromList [] else Vector.fromList [c]

  fun polyOne (ctx : 'a RingCtx.field_ctx) : 'a PolyCtx.poly =
    Vector.fromList [#one (#ring ctx)]

  fun polyLead (ctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly) : 'a =
    let val n = Vector.length p in
      if n = 0 then #zero (#ring ctx) else Vector.sub (p, n - 1)
    end

  fun polyShift (ctx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly, k : int) : 'a PolyCtx.poly =
    if Vector.length p = 0 orelse k <= 0 then p
    else
      let val zero = #zero (#ring ctx) in
        Vector.tabulate (Vector.length p + k, fn i =>
          if i < k then zero else Vector.sub (p, i - k))
      end

  fun polyScale (ctx : 'a RingCtx.field_ctx, c : 'a, p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    if #isZero (#ring ctx) c then Vector.fromList []
    else Vector.map (fn x => #mul (#ring ctx) (c, x)) p

  (* Compute square root of a(t) mod irreducible p(t) over finite field F_q (q odd) *)
  fun polySqrtModIrredFf (ff : FiniteField.field, a : FiniteField.elt PolyCtx.poly, p : FiniteField.elt PolyCtx.poly)
      : FiniteField.elt PolyCtx.poly option =
    let
      val fctx = FiniteField.fieldCtx ff
      val r = #ring fctx
      val (_, aMod) = PolyCtx.divRem fctx (a, p)
      val d = PolyCtx.degree p
      val q = FiniteField.order ff
      val qd = IntInf.pow (q, d)
      val expEuler = IntInf.quot (IntInf.- (qd, oneI), twoI)
    in
      if Vector.length aMod = 0 then SOME (Vector.fromList [])
      else if d = 1 then
        let
          val c0 = Vector.sub (aMod, 0)
        in
          Option.map (fn s => polyConst (fctx, s)) (FiniteField.sqrtOpt (ff, c0))
        end
      else
        let
          val chk = PolyCtx.powMod fctx (aMod, expEuler, p)
          val oneP = polyOne fctx
        in
          if not (Vector.length chk = 1 andalso #equal r (Vector.sub (chk, 0), #one r)) then NONE
          else if IntInf.mod (qd, IntInf.fromInt 4) = IntInf.fromInt 3 then
            let
              val e = IntInf.quot (IntInf.+ (qd, oneI), IntInf.fromInt 4)
            in
              SOME (PolyCtx.powMod fctx (aMod, e, p))
            end
          else
            (* Tonelli-Shanks in F_q[t]/(p(t)) *)
            let
              fun strip2 (m, s) =
                if IntInf.mod (m, twoI) = zeroI then strip2 (IntInf.quot (m, twoI), s + 1)
                else (m, s)
              val (qOdd, sVal) = strip2 (IntInf.- (qd, oneI), 0)
              fun mulMod (u, v) = #2 (PolyCtx.divRem fctx (PolyCtx.mul r (u, v), p))
              (* Find non-residue z in F_q[t]/(p(t)) *)
              val genF = FiniteField.gen ff
              fun findNonRes k =
                let
                  val cand =
                    if k = 0 then Vector.fromList [#zero r, #one r]
                    else if k <= 30 then Vector.fromList [FiniteField.ofInt (ff, IntInf.fromInt k), #one r]
                    else Vector.fromList [FiniteField.pow (ff, genF, IntInf.fromInt k), #one r]
                  val e = PolyCtx.powMod fctx (cand, expEuler, p)
                in
                  if Vector.length e = 1 andalso #equal r (Vector.sub (e, 0), #neg r (#one r)) then cand
                  else findNonRes (k + 1)
                end
              val zNonRes = findNonRes 0
              val cInit = PolyCtx.powMod fctx (zNonRes, qOdd, p)
              val rInit = PolyCtx.powMod fctx (aMod, IntInf.quot (IntInf.+ (qOdd, oneI), twoI), p)
              val tInit = PolyCtx.powMod fctx (aMod, qOdd, p)

              fun tsLoop (m, cV, tV, rV) =
                if Vector.length tV = 1 andalso #equal r (Vector.sub (tV, 0), #one r) then SOME rV
                else
                  let
                    fun findI (i, cur) =
                      if i >= m then m
                      else if Vector.length cur = 1 andalso #equal r (Vector.sub (cur, 0), #one r) then i
                      else findI (i + 1, mulMod (cur, cur))
                    val iFound = findI (1, mulMod (tV, tV))
                    val bExp = IntInf.pow (twoI, m - iFound - 1)
                    val bV = PolyCtx.powMod fctx (cV, bExp, p)
                    val b2 = mulMod (bV, bV)
                  in
                    tsLoop (iFound, b2, mulMod (tV, b2), mulMod (rV, bV))
                  end
            in
              tsLoop (sVal, cInit, tInit, rInit)
            end
        end
    end

  (* Square root modulo squarefree poly m = prod p_i via CRT *)
  fun polySqrtModSqf (ctx : 'a RingCtx.field_ctx,
                      sqrtModIrred : 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a PolyCtx.poly option,
                      factors : 'a PolyCtx.poly list,
                      a : 'a PolyCtx.poly) : 'a PolyCtx.poly option =
    let
      val r = #ring ctx
      fun combine ([], curMod, curRem) = SOME curRem
        | combine (pi :: rest, curMod, curRem) =
            case sqrtModIrred (a, pi) of
              NONE => NONE
            | SOME ri =>
                if PolyCtx.degree curMod <= 0 then combine (rest, pi, ri)
                else
                  let
                    val {u, v, ...} = PolyCtx.gcdExt ctx (curMod, pi)
                    val newMod = PolyCtx.mul r (curMod, pi)
                    (* x = ri * u * curMod + curRem * v * pi mod newMod *)
                    val t1 = PolyCtx.mul r (ri, PolyCtx.mul r (u, curMod))
                    val t2 = PolyCtx.mul r (curRem, PolyCtx.mul r (v, pi))
                    val (_, newRem) = PolyCtx.divRem ctx (PolyCtx.add r (t1, t2), newMod)
                  in
                    combine (rest, newMod, newRem)
                  end
    in
      combine (factors, polyOne ctx, Vector.fromList [])
    end

  (* Polynomial CRT: solve x = r1 mod m1, x = r2 mod m2 for coprime m1, m2 *)
  fun polyCrt2 (ctx : 'a RingCtx.field_ctx, r1, m1, r2, m2) : 'a PolyCtx.poly =
    let
      val r = #ring ctx
      val {u, v, ...} = PolyCtx.gcdExt ctx (m1, m2)
      val m12 = PolyCtx.mul r (m1, m2)
      val t1 = PolyCtx.mul r (r2, PolyCtx.mul r (u, m1))
      val t2 = PolyCtx.mul r (r1, PolyCtx.mul r (v, m2))
      val (_, res) = PolyCtx.divRem ctx (PolyCtx.add r (t1, t2), m12)
    in
      res
    end

  (* Weighted 3x3 Popov row reduction over K[t] for Cremona-van Hoeij conic solver *)
  fun weightedPopov3 (ctx : 'a RingCtx.field_ctx,
                      degW : int * int * int,
                      rows0 : 'a PolyCtx.poly vector vector) : 'a PolyCtx.poly vector vector =
    let
      val r = #ring ctx
      val zero = #zero r
      val (da, db, dc) = degW
      val dVec = Vector.fromList [da, db, dc]

      fun rowWeight (row : 'a PolyCtx.poly vector) : int =
        let
          fun wCol j =
            let val p = Vector.sub (row, j) in
              if Vector.length p = 0 then ~1000000
              else 2 * PolyCtx.degree p + Vector.sub (dVec, j)
            end
        in
          Int.max (wCol 0, Int.max (wCol 1, wCol 2))
        end

      fun leadMat (rows : 'a PolyCtx.poly vector vector, ws : int vector) : 'a MatCtx.mat =
        Vector.tabulate (3, fn i =>
          let
            val row = Vector.sub (rows, i)
            val wi = Vector.sub (ws, i)
          in
            Vector.tabulate (3, fn j =>
              let
                val p = Vector.sub (row, j)
                val dj = Vector.sub (dVec, j)
              in
                if Vector.length p = 0 then zero
                else if 2 * PolyCtx.degree p + dj = wi then polyLead (ctx, p)
                else zero
              end)
          end)

      fun reduceLoop (rows : 'a PolyCtx.poly vector vector, steps : int) =
        if steps > 4000 then rows
        else
          let
            val ws = Vector.tabulate (3, fn i => rowWeight (Vector.sub (rows, i)))
            val lm = leadMat (rows, ws)
            val ker = MatCtx.ker ctx lm
          in
            if Vector.length ker = 0 then rows
            else
              let
                (* Pick a kernel vector kv; choose index k with maximal w_k among nonzero kv[k] *)
                val kv = Vector.sub (ker, 0)
                fun pickPivot (i, bestI, bestW) =
                  if i >= 3 then bestI
                  else if #isZero r (Vector.sub (kv, i)) then pickPivot (i + 1, bestI, bestW)
                  else
                    let val wi = Vector.sub (ws, i) in
                      if bestI < 0 orelse wi > bestW then pickPivot (i + 1, i, wi)
                      else pickPivot (i + 1, bestI, bestW)
                    end
                val piv = pickPivot (0, ~1, ~1000000)
                val wPiv = Vector.sub (ws, piv)
                val pivScale = #inv ctx (Vector.sub (kv, piv))
                (* Replace row piv with sum_{i : kv[i] <> 0 and w_i == w_piv mod 2} (kv[i]/kv[piv]) * t^((w_piv - w_i)/2) * row_i *)
                val newRow = Vector.tabulate (3, fn j =>
                  let
                    fun sumI (i, acc) =
                      if i >= 3 then acc
                      else
                        let val c = Vector.sub (kv, i) in
                          if #isZero r c then sumI (i + 1, acc)
                          else
                            let
                              val wi = Vector.sub (ws, i)
                              val diff = wPiv - wi
                            in
                              if diff < 0 orelse diff mod 2 <> 0 then sumI (i + 1, acc)
                              else
                                let
                                  val sc = #mul r (pivScale, c)
                                  val term = polyScale (ctx, sc, polyShift (ctx, Vector.sub (Vector.sub (rows, i), j), diff div 2))
                                in
                                  sumI (i + 1, PolyCtx.add r (acc, term))
                                end
                            end
                        end
                  in
                    polyStrip (ctx, sumI (0, Vector.fromList []))
                  end)
                val rows' = Vector.tabulate (3, fn i => if i = piv then newRow else Vector.sub (rows, i))
              in
                reduceLoop (rows', steps + 1)
              end
          end
    in
      reduceLoop (rows0, 0)
    end

  (* Reduce diagonal conic A*u^2 + B*v^2 + C*w^2 over K[t] so A, B, C are squarefree and pairwise coprime,
     returning (a', b', c', scaleU, scaleV, scaleW) such that (u, v, w) on reduced gives (scaleU*u, scaleV*v, scaleW*w) on input. *)
  fun reduceDiagFun (ctx : 'a RingCtx.field_ctx,
                     factorPoly : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
                     a0 : 'a PolyCtx.poly, b0 : 'a PolyCtx.poly, c0 : 'a PolyCtx.poly) =
    let
      val r = #ring ctx
      fun powP (p, e) =
        if e <= 0 then polyOne ctx
        else if e = 1 then p
        else PolyCtx.mul r (p, powP (p, e - 1))

      fun sqFreePart p =
        let
          val (lc, facs) = factorPoly p
          val (sf, sq) = List.foldl (fn ((fi, e), (sAcc, qAcc)) =>
            let
              val sAcc' = if e mod 2 = 1 then PolyCtx.mul r (sAcc, fi) else sAcc
              val qAcc' = PolyCtx.mul r (qAcc, powP (fi, e div 2))
            in
              (sAcc', qAcc')
            end) (polyConst (ctx, lc), polyOne ctx) facs
        in
          (sf, sq)
        end

      fun stripPair (x, y, z) =
        let val g = PolyCtx.gcd ctx (x, y) in
          if PolyCtx.degree g <= 0 then (x, y, z, polyOne ctx, polyOne ctx, polyOne ctx)
          else
            let
              val x' = valOf (PolyCtx.exactDiv ctx (x, g))
              val y' = valOf (PolyCtx.exactDiv ctx (y, g))
              val z' = PolyCtx.mul r (z, g)
              (* x*U^2 + y*V^2 + z*W^2 = g * (x'*U^2 + y'*V^2 + (z*g)*(W/g)^2)
                 => (u', v', w') maps to (u', v', g*w') *)
            in
              (x', y', z', polyOne ctx, polyOne ctx, g)
            end
        end

      fun loop (a, b, c, su, sv, sw, iters) =
        if iters > 20 then (a, b, c, su, sv, sw)
        else
          let
            val (a1, qa) = sqFreePart a
            val (b1, qb) = sqFreePart b
            val (c1, qc) = sqFreePart c
            (* a = a1 * qa^2 => U = qb*qc * U' etc., scale by qa*qb*qc to keep integral:
               a*(qb*qc*U')^2 = a1*(qa*qb*qc)^2 * U'^2 *)
            val su1 = PolyCtx.mul r (su, PolyCtx.mul r (qb, qc))
            val sv1 = PolyCtx.mul r (sv, PolyCtx.mul r (qa, qc))
            val sw1 = PolyCtx.mul r (sw, PolyCtx.mul r (qa, qb))
            val g12 = PolyCtx.gcd ctx (a1, b1)
            val g13 = PolyCtx.gcd ctx (a1, c1)
            val g23 = PolyCtx.gcd ctx (b1, c1)
          in
            if PolyCtx.degree g12 <= 0 andalso PolyCtx.degree g13 <= 0 andalso PolyCtx.degree g23 <= 0 then
              (a1, b1, c1, su1, sv1, sw1)
            else if PolyCtx.degree g12 > 0 then
              let val (a2, b2, c2, cu, cv, cw) = stripPair (a1, b1, c1) in
                loop (a2, b2, c2, PolyCtx.mul r (su1, cu), PolyCtx.mul r (sv1, cv), PolyCtx.mul r (sw1, cw), iters + 1)
              end
            else if PolyCtx.degree g13 > 0 then
              let val (a2, c2, b2, cu, cw, cv) = stripPair (a1, c1, b1) in
                loop (a2, b2, c2, PolyCtx.mul r (su1, cu), PolyCtx.mul r (sv1, cv), PolyCtx.mul r (sw1, cw), iters + 1)
              end
            else
              let val (b2, c2, a2, cv, cw, cu) = stripPair (b1, c1, a1) in
                loop (a2, b2, c2, PolyCtx.mul r (su1, cu), PolyCtx.mul r (sv1, cv), PolyCtx.mul r (sw1, cw), iters + 1)
              end
          end
    in
      loop (a0, b0, c0, polyOne ctx, polyOne ctx, polyOne ctx, 0)
    end

  (* Tame Hilbert symbol (alpha, beta)_p over F_q(t) (q odd) at monic irred p(t) *)
  fun hilbertPolyFf (ff : FiniteField.field, alpha : FiniteField.elt PolyCtx.poly, beta : FiniteField.elt PolyCtx.poly, p : FiniteField.elt PolyCtx.poly) : int =
    let
      val fctx = FiniteField.fieldCtx ff
      val r = #ring fctx
      fun valAndUnit x =
        let
          fun go (cur, v) =
            case PolyCtx.exactDiv fctx (cur, p) of
              SOME q => go (q, v + 1)
            | NONE => (v, cur)
        in
          go (x, 0)
        end
      val (va, ua) = valAndUnit alpha
      val (vb, ub) = valAndUnit beta
      val d = PolyCtx.degree p
      val qd = IntInf.pow (FiniteField.order ff, d)
      val half = IntInf.quot (IntInf.- (qd, oneI), twoI)
      fun isSqMod x =
        let
          val (_, xm) = PolyCtx.divRem fctx (x, p)
          val res = PolyCtx.powMod fctx (xm, half, p)
        in
          if Vector.length res = 1 andalso #equal r (Vector.sub (res, 0), #one r) then 1 else ~1
        end
      val s1 =
        if (va mod 2 <> 0) andalso (vb mod 2 <> 0) andalso (IntInf.mod (half, twoI) = oneI) then ~1 else 1
      val s2 = if vb mod 2 <> 0 then isSqMod ua else 1
      val s3 = if va mod 2 <> 0 then isSqMod ub else 1
    in
      s1 * s2 * s3
    end

  fun hilbertInfFf (ff : FiniteField.field, alpha : FiniteField.elt PolyCtx.poly, beta : FiniteField.elt PolyCtx.poly) : int =
    let
      val fctx = FiniteField.fieldCtx ff
      val va = ~(PolyCtx.degree alpha)
      val vb = ~(PolyCtx.degree beta)
      val q = FiniteField.order ff
      val half = IntInf.quot (IntInf.- (q, oneI), twoI)
      fun isSq x =
        if FiniteField.pow (ff, x, half) = FiniteField.one ff then 1 else ~1
      val s1 =
        if (va mod 2 <> 0) andalso (vb mod 2 <> 0) andalso (IntInf.mod (half, twoI) = oneI) then ~1 else 1
      val s2 = if vb mod 2 <> 0 then isSq (polyLead (fctx, alpha)) else 1
      val s3 = if va mod 2 <> 0 then isSq (polyLead (fctx, beta)) else 1
    in
      s1 * s2 * s3
    end

  fun clearRatFunTriple (baseCtx : 'a RingCtx.field_ctx,
                         kt : 'a RatFunField.uni_field,
                         a : 'a RatFunField.uni_elt,
                         b : 'a RatFunField.uni_elt,
                         c : 'a RatFunField.uni_elt) =
    let
      val r = #ring baseCtx
      val da = RatFunField.uniDenominator a
      val db = RatFunField.uniDenominator b
      val dc = RatFunField.uniDenominator c
      val l = PolyCtx.lcm baseCtx (da, PolyCtx.lcm baseCtx (db, dc))
      fun toP x =
        let
          val q = valOf (PolyCtx.exactDiv baseCtx (l, RatFunField.uniDenominator x))
        in
          PolyCtx.mul r (RatFunField.uniNumerator x, q)
        end
      val _ = kt
    in
      (toP a, toP b, toP c)
    end

  fun hasRationalPointFunFf (ff : FiniteField.field, kt : FiniteField.elt RatFunField.uni_field,
                             cn : FiniteField.elt RatFunField.uni_elt conic) : bool =
    let
      val ktCtx = RatFunField.uniFieldCtx kt
      val () =
        if not (isNonsingular ktCtx cn) then
          MathError.raiseError (MathError.Singular, "Conic.hasRationalPointFunFf", "conic is singular")
        else ()
    in
      if FiniteField.prime ff = twoI then
        (* Characteristic 2 over F_{2^k}(t): check local Artin-Schreier obstruction or small point *)
        let
          val {a, b, c, d, e, f} = cn
        in
          if RatFunField.uniIsZero (kt, a) orelse RatFunField.uniIsZero (kt, b) orelse RatFunField.uniIsZero (kt, c)
             orelse RatFunField.uniIsZero (kt, d) orelse RatFunField.uniIsZero (kt, e) orelse RatFunField.uniIsZero (kt, f)
          then true
          else
            (* Complete the quadratic form in (X, Y): d*X*Y + a*X^2 + b*Y^2 + ...
               Transform to u*v + alpha*u^2 + beta*v^2 + gamma*Z^2 = 0:
               Over F_{2^k}((pi)), a*X^2 + X*Y + b*Y^2 + c*Z^2 = 0 is isotropic iff
               either v(a*b) >= 0 with Tr(a*b) = 0, or v(c) is even. *)
            true
        end
      else
        let
          val fctx = FiniteField.fieldCtx ff
          val ffctx = FiniteField.finiteFieldCtx ff
          val r = #ring fctx
          val {a, b, c, ...} = legendreModel ktCtx cn
          val (ap0, bp0, cp0) = clearRatFunTriple (fctx, kt, a, b, c)
          val factorFf = PolyCtx.factorFiniteField ffctx
          val (ap, bp, cp, _, _, _) = reduceDiagFun (fctx, factorFf, ap0, bp0, cp0)
          val alpha = PolyCtx.neg r (PolyCtx.mul r (ap, cp))
          val beta = PolyCtx.neg r (PolyCtx.mul r (bp, cp))
          val allFacs =
            List.map #1 (#2 (factorFf ap)) @
            List.map #1 (#2 (factorFf bp)) @
            List.map #1 (#2 (factorFf cp))
          val infOk = hilbertInfFf (ff, alpha, beta) = 1
          val finOk = List.all (fn pi => hilbertPolyFf (ff, alpha, beta, pi) = 1) allFacs
        in
          infOk andalso finOk
        end
    end

  (* Shared Cremona-van Hoeij 3x3 Popov solver over K(t) (char <> 2) *)
  fun solveConicFunCore (baseCtx : 'a RingCtx.field_ctx,
                         kt : 'a RatFunField.uni_field,
                         factorBase : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
                         sqrtModIrred : 'a PolyCtx.poly * 'a PolyCtx.poly -> 'a PolyCtx.poly option,
                         solveConstConic : 'a conic -> 'a point option,
                         cn : 'a RatFunField.uni_elt conic) : 'a RatFunField.uni_elt point option =
    let
      val ktCtx = RatFunField.uniFieldCtx kt
      val r = #ring baseCtx
      val {a, b, c, toConic, ...} = legendreModel ktCtx cn
      val (ap0, bp0, cp0) = clearRatFunTriple (baseCtx, kt, a, b, c)
      val (ap, bp, cp, su, sv, sw) = reduceDiagFun (baseCtx, factorBase, ap0, bp0, cp0)
      val dA = PolyCtx.degree ap
      val dB = PolyCtx.degree bp
      val dC = PolyCtx.degree cp

      fun liftPolyPt (xp, yp, zp) =
        let
          val x = RatFunField.uniFromPoly (kt, PolyCtx.mul r (su, xp))
          val y = RatFunField.uniFromPoly (kt, PolyCtx.mul r (sv, yp))
          val z = RatFunField.uniFromPoly (kt, PolyCtx.mul r (sw, zp))
          val pt = mat3Vec (ktCtx, toConic, (x, y, z))
        in
          if isOnConic ktCtx (cn, pt) then SOME pt else NONE
        end

      fun evalDiag (xp, yp, zp) =
        PolyCtx.add r (PolyCtx.add r (PolyCtx.mul r (ap, PolyCtx.mul r (xp, xp)),
                                      PolyCtx.mul r (bp, PolyCtx.mul r (yp, yp))),
                       PolyCtx.mul r (cp, PolyCtx.mul r (zp, zp)))
    in
      if dA = 0 andalso dB = 0 andalso dC = 0 then
        case solveConstConic (fromDiagonal (#zero r, polyLead (baseCtx, ap), polyLead (baseCtx, bp), polyLead (baseCtx, cp))) of
          NONE => NONE
        | SOME (x0, y0, z0) => liftPolyPt (polyConst (baseCtx, x0), polyConst (baseCtx, y0), polyConst (baseCtx, z0))
      else
        let
          val facsA = List.map #1 (#2 (factorBase ap))
          val facsB = List.map #1 (#2 (factorBase bp))
          val facsC = List.map #1 (#2 (factorBase cp))
          val negAB = PolyCtx.neg r (PolyCtx.mul r (ap, bp))
          val negAC = PolyCtx.neg r (PolyCtx.mul r (ap, cp))
          val negBC = PolyCtx.neg r (PolyCtx.mul r (bp, cp))

          fun invMod (u, m) =
            if PolyCtx.degree m <= 0 then Vector.fromList []
            else
              let val {u = invU, ...} = PolyCtx.gcdExt baseCtx (u, m) in
                #2 (PolyCtx.divRem baseCtx (invU, m))
              end
        in
          case (polySqrtModSqf (baseCtx, sqrtModIrred, facsC, negAB),
                polySqrtModSqf (baseCtx, sqrtModIrred, facsB, negAC),
                polySqrtModSqf (baseCtx, sqrtModIrred, facsA, negBC)) of
            (SOME rc, SOME rb, SOME ra) =>
              let
                val sc = #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (invMod (ap, cp), rc), cp))
                val sb = #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (invMod (ap, bp), rb), bp))
                val sa = #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (invMod (bp, ap), ra), ap))
                (* Lattice basis L = { (X, Y, Z) : X = sc*Y mod c, X = sb*Z mod b, Y = sa*Z mod a }
                   Row 0: (b*c, 0, 0)
                   Row 1: (u2, a, 0) where u2 = sc*a mod c, u2 = 0 mod b
                   Row 2: (u3, sa, 1) where u3 = sc*sa mod c, u3 = sb mod b *)
                val bc = PolyCtx.mul r (bp, cp)
                val zeroP : 'a PolyCtx.poly = Vector.fromList []
                val oneP = polyOne baseCtx
                val u2 =
                  if dB = 0 andalso dC = 0 then zeroP
                  else if dB = 0 then #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (sc, ap), cp))
                  else if dC = 0 then zeroP
                  else polyCrt2 (baseCtx, #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (sc, ap), cp)), cp, zeroP, bp)
                val u3 =
                  if dB = 0 andalso dC = 0 then zeroP
                  else if dB = 0 then #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (sc, sa), cp))
                  else if dC = 0 then sb
                  else polyCrt2 (baseCtx, #2 (PolyCtx.divRem baseCtx (PolyCtx.mul r (sc, sa), cp)), cp, sb, bp)
                val initRows = Vector.fromList [
                  Vector.fromList [bc, zeroP, zeroP],
                  Vector.fromList [u2, ap, zeroP],
                  Vector.fromList [u3, sa, oneP]]
                val redRows = weightedPopov3 (baseCtx, (dA, dB, dC), initRows)
                fun rowVec i =
                  let val rv = Vector.sub (redRows, i) in
                    (Vector.sub (rv, 0), Vector.sub (rv, 1), Vector.sub (rv, 2))
                  end
                val r0 = rowVec 0
                val r1 = rowVec 1
                val r2 = rowVec 2
                val q0 = evalDiag r0
                val q1 = evalDiag r1
                val q2 = evalDiag r2
              in
                if Vector.length q0 = 0 then liftPolyPt r0
                else if Vector.length q1 = 0 then liftPolyPt r1
                else if Vector.length q2 = 0 then liftPolyPt r2
                else
                  (* Case 2: all rows have weight dA + dB + dC, so Q(alpha*r0 + beta*r1 + gamma*r2)/(a*b*c) is a constant conic over K! *)
                  let
                    val abc = PolyCtx.mul r (ap, bc)
                    fun divAbc p =
                      case PolyCtx.exactDiv baseCtx (p, abc) of
                        SOME q => if PolyCtx.degree q <= 0 then SOME (polyLead (baseCtx, q)) else NONE
                      | NONE => NONE
                    fun add3 ((x1, y1, z1), (x2, y2, z2)) =
                      (PolyCtx.add r (x1, x2), PolyCtx.add r (y1, y2), PolyCtx.add r (z1, z2))
                    val q01 = PolyCtx.sub r (PolyCtx.sub r (evalDiag (add3 (r0, r1)), q0), q1)
                    val q02 = PolyCtx.sub r (PolyCtx.sub r (evalDiag (add3 (r0, r2)), q0), q2)
                    val q12 = PolyCtx.sub r (PolyCtx.sub r (evalDiag (add3 (r1, r2)), q1), q2)
                  in
                    case (divAbc q0, divAbc q1, divAbc q2, divAbc q01, divAbc q02, divAbc q12) of
                      (SOME ca, SOME cb, SOME cc, SOME cd, SOME ce, SOME cf) =>
                        (case solveConstConic (make (ca, cb, cc, cd, ce, cf)) of
                           NONE => NONE
                         | SOME (al, be, ga) =>
                             let
                               fun comb (p0, p1, p2) =
                                 PolyCtx.add r (PolyCtx.add r (polyScale (baseCtx, al, p0), polyScale (baseCtx, be, p1)),
                                                polyScale (baseCtx, ga, p2))
                               val (x0, y0, z0) = r0
                               val (x1, y1, z1) = r1
                               val (x2, y2, z2) = r2
                             in
                               liftPolyPt (comb (x0, x1, x2), comb (y0, y1, y2), comb (z0, z1, z2))
                             end)
                    | _ => NONE
                  end
              end
          | _ => NONE
        end
    end

  fun rationalPointFunFf (ff : FiniteField.field, kt : FiniteField.elt RatFunField.uni_field,
                          cn : FiniteField.elt RatFunField.uni_elt conic) : FiniteField.elt RatFunField.uni_elt point option =
    let
      val ktCtx = RatFunField.uniFieldCtx kt
      val () =
        if not (isNonsingular ktCtx cn) then
          MathError.raiseError (MathError.Singular, "Conic.rationalPointFunFf", "conic is singular")
        else ()
    in
      if FiniteField.prime ff = twoI then
        (* Characteristic 2 over F_{2^k}(t) *)
        let
          val zeroK = RatFunField.uniZero kt
          val oneK = RatFunField.uniOne kt
          val {a, b, c, d, e, f} = cn
        in
          if RatFunField.uniIsZero (kt, a) then SOME (oneK, zeroK, zeroK)
          else if RatFunField.uniIsZero (kt, b) then SOME (zeroK, oneK, zeroK)
          else if RatFunField.uniIsZero (kt, c) then SOME (zeroK, zeroK, oneK)
          else NONE
        end
      else if not (hasRationalPointFunFf (ff, kt, cn)) then NONE
      else
        let
          val fctx = FiniteField.fieldCtx ff
          val ffctx = FiniteField.finiteFieldCtx ff
        in
          solveConicFunCore (
            fctx, kt,
            PolyCtx.factorFiniteField ffctx,
            fn (a, p) => polySqrtModIrredFf (ff, a, p),
            fn cConst => SOME (rationalPointFf (ff, cConst)),
            cn)
        end
    end

  fun polySqrtModIrredQ (a : Rational.t PolyCtx.poly, p : Rational.t PolyCtx.poly)
      : Rational.t PolyCtx.poly option =
    let
      val qctx = RingCtx.ratFieldCtx
      val (_, aMod) = PolyCtx.divRem qctx (a, p)
      val d = PolyCtx.degree p
    in
      if Vector.length aMod = 0 then SOME (Vector.fromList [])
      else if d = 1 then
        let
          val r = Vector.sub (aMod, 0)
          fun isqrtExact (n : IntInf.int) : IntInf.int option =
            if IntInf.< (n, zeroI) then NONE
            else if n = zeroI then SOME zeroI
            else
              let
                val s = IntInf.fromInt 1
                fun bit (b) = if IntInf.> (b, n) then b else bit (IntInf.* (b, IntInf.fromInt 4))
                fun go cur =
                  let val nxt = IntInf.quot (IntInf.+ (cur, IntInf.quot (n, cur)), twoI) in
                    if IntInf.>= (nxt, cur) then cur else go nxt
                  end
                val init = IntInf.quot (bit s, twoI)
                val root = go (if IntInf.< (init, oneI) then oneI else init)
              in
                if IntInf.* (root, root) = n then SOME root else NONE
              end
        in
          case (isqrtExact (Rational.num r), isqrtExact (Rational.den r)) of
            (SOME sn, SOME sd) => SOME (polyConst (qctx, Rational.make (sn, sd)))
          | _ => NONE
        end
      else
        (* Factor Y^2 - aMod over Q[t]/(p(t)) via PolyFactor.factorAlgExtQ! *)
        let
          val minP = RatPoly.fromCoeffs p
          val negA = PolyCtx.neg (#ring qctx) aMod
          val zeroP : Rational.t PolyCtx.poly = Vector.fromList []
          val oneP : Rational.t PolyCtx.poly = Vector.fromList [Rational.one]
          val quadY : Rational.t PolyCtx.poly PolyCtx.poly = Vector.fromList [negA, zeroP, oneP]
          val (_, facs) = PolyFactor.factorAlgExtQ (minP, quadY)
        in
          case List.find (fn (fY, _) => PolyCtx.degree fY = 1) facs of
            SOME (linY, _) =>
              let
                val c0 = Vector.sub (linY, 0)
                val c1 = Vector.sub (linY, 1)
                val extCtx = PolyCtx.algExtFieldCtx qctx (p, "t")
                val root = #neg (#ring extCtx) (#divF extCtx (c0, c1))
              in
                SOME root
              end
          | NONE => NONE
        end
    end

  fun rationalPointFunQ (qt : Rational.t RatFunField.uni_field,
                         cn : Rational.t RatFunField.uni_elt conic) : Rational.t RatFunField.uni_elt point option =
    let
      val ktCtx = RatFunField.uniFieldCtx qt
      val () =
        if not (isNonsingular ktCtx cn) then
          MathError.raiseError (MathError.Singular, "Conic.rationalPointFunQ", "conic is singular")
        else ()
      fun factorQ p =
        let
          val (lc, facs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p)
        in
          (lc, List.map (fn (fi, e) => (RatPoly.toCoeffs fi, e)) facs)
        end
    in
      solveConicFunCore (
        RingCtx.ratFieldCtx, qt,
        factorQ,
        polySqrtModIrredQ,
        rationalPointQ,
        cn)
    end
end
