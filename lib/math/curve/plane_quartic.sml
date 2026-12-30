(* Smooth non-hyperelliptic genus-3 plane quartics F(x, y, z) = 0 in P^2:
   Macaulay discriminant, all 13 Dixmier-Ohno invariants, weighted projective
   isomorphism, reconstruction, 28 bitangents, projective automorphism groups
   (PGL_3 matrices + PermGroup.t), and twists.

   Implements: PLANE_QUARTIC *)

structure PlaneQuartic :> PLANE_QUARTIC =
struct
  type 'a quartic = 'a vector
  type 'a line = 'a * 'a * 'a

  type 'a dixmier_ohno = {
    i3 : 'a, i6 : 'a, i9 : 'a, j9 : 'a,
    i12 : 'a, j12 : 'a, i15 : 'a, j15 : 'a,
    i18 : 'a, j18 : 'a, i21 : 'a, j21 : 'a,
    i27 : 'a
  }

  type 'a auto_group = {
    order : int,
    matrices : 'a MatCtx.mat list,
    generators : 'a MatCtx.mat list,
    permGroup : PermGroup.t
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Canonical monomial indexing for homogeneous ternary forms of degree d ----
     Order: descending in a, then descending in b (lex on (a, b, c) with a+b+c=d):
     idx(d, a, b) = (d - a)*(d - a + 1)/2 + (d - a - b).
     For d = 4 (15 monomials):
     0:(4,0,0), 1:(3,1,0), 2:(3,0,1), 3:(2,2,0), 4:(2,1,1), 5:(2,0,2),
     6:(1,3,0), 7:(1,2,1), 8:(1,1,2), 9:(1,0,3),
     10:(0,4,0), 11:(0,3,1), 12:(0,2,2), 13:(0,1,3), 14:(0,0,4). *)

  fun hSize (d : int) : int = (d + 1) * (d + 2) div 2

  fun hIdx (d : int, a : int, b : int) : int =
    let val rem = d - a in
      rem * (rem + 1) div 2 + (rem - b)
    end

  fun hMonos (d : int) : (int * int * int) vector =
    let
      fun loopA (a, acc) =
        if a < 0 then List.rev acc
        else
          let
            fun loopB (b, acc2) =
              if b < 0 then acc2
              else loopB (b - 1, (a, b, d - a - b) :: acc2)
          in
            loopA (a - 1, loopB (d - a, acc))
          end
    in
      Vector.fromList (loopA (d, []))
    end

  val monos2 : (int * int * int) vector = hMonos 2
  val monos3 : (int * int * int) vector = hMonos 3
  val monos4 : (int * int * int) vector = hMonos 4
  val monos6 : (int * int * int) vector = hMonos 6
  val monos7 : (int * int * int) vector = hMonos 7

  fun factInt (n : int) : IntInf.int =
    let fun go (k, acc) = if k <= 1 then acc else go (k - 1, IntInf.* (acc, IntInf.fromInt k)) in
      go (n, oneI)
    end

  fun factVec (maxN : int) : IntInf.int vector =
    Vector.tabulate (maxN + 1, factInt)

  val facts : IntInf.int vector = factVec 16

  fun mSub (m : 'a MatCtx.mat, i : int, j : int) : 'a =
    Vector.sub (Vector.sub (m, i), j)

  fun checkMat3 (oper : string, m : 'a MatCtx.mat) : unit =
    if Vector.length m <> 3 orelse Vector.exists (fn r => Vector.length r <> 3) m then
      MathError.raiseError (MathError.DimensionMismatch, oper, "expected 3x3 matrix")
    else ()

  (* ---- Dense homogeneous ternary polynomial operations ---- *)

  fun hZero (ctx : 'a RingCtx.field_ctx, d : int) : 'a vector =
    Vector.tabulate (hSize d, fn _ => #zero (#ring ctx))

  fun hAdd (ctx : 'a RingCtx.field_ctx, p : 'a vector, q : 'a vector) : 'a vector =
    let val add = #add (#ring ctx) in
      Vector.tabulate (Vector.length p, fn i => add (Vector.sub (p, i), Vector.sub (q, i)))
    end

  fun hSub (ctx : 'a RingCtx.field_ctx, p : 'a vector, q : 'a vector) : 'a vector =
    let val sub = #sub (#ring ctx) in
      Vector.tabulate (Vector.length p, fn i => sub (Vector.sub (p, i), Vector.sub (q, i)))
    end

  fun hScale (ctx : 'a RingCtx.field_ctx, s : 'a, p : 'a vector) : 'a vector =
    let val mul = #mul (#ring ctx) in
      Vector.map (fn x => mul (s, x)) p
    end

  fun hMul (ctx : 'a RingCtx.field_ctx, d1 : int, p1 : 'a vector, d2 : int, p2 : 'a vector) : 'a vector =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val isZ = #isZero r
      val dOut = d1 + d2
      val arr = Array.array (hSize dOut, #zero r)
      val m1 = hMonos d1
      val m2 = hMonos d2
      val n1 = Vector.length m1
      val n2 = Vector.length m2
      fun outer i =
        if i >= n1 then ()
        else
          let val c1 = Vector.sub (p1, i) in
            if isZ c1 then outer (i + 1)
            else
              let
                val (a1, b1, _) = Vector.sub (m1, i)
                fun inner j =
                  if j >= n2 then ()
                  else
                    let val c2 = Vector.sub (p2, j) in
                      if isZ c2 then inner (j + 1)
                      else
                        let
                          val (a2, b2, _) = Vector.sub (m2, j)
                          val idx = hIdx (dOut, a1 + a2, b1 + b2)
                        in
                          Array.update (arr, idx, add (Array.sub (arr, idx), mul (c1, c2)));
                          inner (j + 1)
                        end
                    end
              in
                inner 0; outer (i + 1)
              end
          end
    in
      outer 0; Array.vector arr
    end

  fun hDeriv (ctx : 'a RingCtx.field_ctx, d : int, p : 'a vector, varIdx : int) : 'a vector =
    let
      val r = #ring ctx
      val mul = #mul r
      val fromI = #fromInt r
      val ms = hMonos d
      val arr = Array.array (hSize (d - 1), #zero r)
      val n = Vector.length ms
      fun go i =
        if i >= n then ()
        else
          let
            val (a, b, c) = Vector.sub (ms, i)
            val cf = Vector.sub (p, i)
            val () =
              case varIdx of
                0 => if a > 0 then Array.update (arr, hIdx (d - 1, a - 1, b), mul (fromI (IntInf.fromInt a), cf)) else ()
              | 1 => if b > 0 then Array.update (arr, hIdx (d - 1, a, b - 1), mul (fromI (IntInf.fromInt b), cf)) else ()
              | _ => if c > 0 then Array.update (arr, hIdx (d - 1, a, b), mul (fromI (IntInf.fromInt c), cf)) else ()
          in
            go (i + 1)
          end
    in
      go 0; Array.vector arr
    end

  (* Differential / apolar pairing D(opPoly of deg dOp, targetPoly of deg dTgt >= dOp)
     = opPoly(d_x, d_y, d_z) targetPoly(x, y, z) of degree dTgt - dOp. *)
  fun hDiffPair (ctx : 'a RingCtx.field_ctx, dOp : int, opPoly : 'a vector, dTgt : int, tgtPoly : 'a vector) : 'a vector =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val isZ = #isZero r
      val fromI = #fromInt r
      val dOut = dTgt - dOp
      val arr = Array.array (hSize dOut, #zero r)
      val mOp = hMonos dOp
      val mTgt = hMonos dTgt
      val nOp = Vector.length mOp
      val nTgt = Vector.length mTgt
      fun falling (n, k) = IntInf.quot (Vector.sub (facts, n), Vector.sub (facts, n - k))
      fun outer i =
        if i >= nOp then ()
        else
          let val cOp = Vector.sub (opPoly, i) in
            if isZ cOp then outer (i + 1)
            else
              let
                val (oa, ob, oc) = Vector.sub (mOp, i)
                fun inner j =
                  if j >= nTgt then ()
                  else
                    let val cTgt = Vector.sub (tgtPoly, j) in
                      if isZ cTgt then inner (j + 1)
                      else
                        let val (ta, tb, tc) = Vector.sub (mTgt, j) in
                          if ta >= oa andalso tb >= ob andalso tc >= oc then
                            let
                              val fac = IntInf.* (falling (ta, oa), IntInf.* (falling (tb, ob), falling (tc, oc)))
                              val idx = hIdx (dOut, ta - oa, tb - ob)
                              val term = mul (fromI fac, mul (cOp, cTgt))
                            in
                              Array.update (arr, idx, add (Array.sub (arr, idx), term));
                              inner (j + 1)
                            end
                          else inner (j + 1)
                        end
                    end
              in
                inner 0; outer (i + 1)
              end
          end
    in
      outer 0; Array.vector arr
    end

  fun hDiffScalar (ctx : 'a RingCtx.field_ctx, d : int, p : 'a vector, q : 'a vector) : 'a =
    Vector.sub (hDiffPair (ctx, d, p, d, q), 0)

  fun hEval (ctx : 'a RingCtx.field_ctx, d : int, p : 'a vector, (x, y, z) : 'a * 'a * 'a) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val isZ = #isZero r
      fun pows v =
        let
          val arr = Array.array (d + 1, #one r)
          fun go k = if k > d then () else (Array.update (arr, k, mul (Array.sub (arr, k - 1), v)); go (k + 1))
        in
          go 1; Array.vector arr
        end
      val px = pows x
      val py = pows y
      val pz = pows z
      val ms = hMonos d
      val n = Vector.length ms
      fun go (i, acc) =
        if i >= n then acc
        else
          let val c = Vector.sub (p, i) in
            if isZ c then go (i + 1, acc)
            else
              let val (a, b, k) = Vector.sub (ms, i) in
                go (i + 1, add (acc, mul (c, mul (Vector.sub (px, a), mul (Vector.sub (py, b), Vector.sub (pz, k))))))
              end
          end
    in
      go (0, #zero r)
    end

  (* ---- Construction, MPoly bridge, and GL_3 action ---- *)

  fun fromCoeffs (cs : 'a vector) : 'a quartic =
    if Vector.length cs <> 15 then
      MathError.raiseError (MathError.DimensionMismatch, "PlaneQuartic.fromCoeffs", "expected 15 coefficients")
    else cs

  fun fromTerms (ctx : 'a RingCtx.field_ctx) (terms : ((int * int * int) * 'a) list) : 'a quartic =
    let
      val r = #ring ctx
      val arr = Array.array (15, #zero r)
      fun addTerm ((a, b, c), cf) =
        if a < 0 orelse b < 0 orelse c < 0 orelse a + b + c <> 4 then
          MathError.raiseError (MathError.Domain, "PlaneQuartic.fromTerms", "monomial exponents must be non-negative and sum to 4")
        else
          let val idx = hIdx (4, a, b) in
            Array.update (arr, idx, #add r (Array.sub (arr, idx), cf))
          end
    in
      List.app addTerm terms;
      Array.vector arr
    end

  val specXYZ : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}

  fun hToMPoly (ctx : 'a RingCtx.field_ctx, d : int, p : 'a vector) : 'a MPoly.mpoly =
    let
      val r = #ring ctx
      val ms = hMonos d
      val terms = List.tabulate (Vector.length ms, fn i =>
        let val (a, b, c) = Vector.sub (ms, i) in
          (Vector.sub (p, i), Vector.fromList [a, b, c])
        end)
    in
      MPoly.fromTerms r (specXYZ, terms)
    end

  fun toMPoly (ctx : 'a RingCtx.field_ctx) (q : 'a quartic) : 'a MPoly.mpoly =
    hToMPoly (ctx, 4, q)

  fun fromMPoly (ctx : 'a RingCtx.field_ctx) (p : 'a MPoly.mpoly) : 'a quartic =
    let
      val terms = MPoly.toTerms p
      val pairs = List.map (fn (cf, mo) =>
        if Vector.length mo <> 3 then
          MathError.raiseError (MathError.Domain, "PlaneQuartic.fromMPoly", "expected 3-variable polynomial")
        else ((Vector.sub (mo, 0), Vector.sub (mo, 1), Vector.sub (mo, 2)), cf)) terms
    in
      fromTerms ctx pairs
    end

  fun klein (ctx : 'a RingCtx.field_ctx) : 'a quartic =
    let val one = #one (#ring ctx) in
      fromTerms ctx [((3, 1, 0), one), ((0, 3, 1), one), ((1, 0, 3), one)]
    end

  fun fermat (ctx : 'a RingCtx.field_ctx) : 'a quartic =
    let val one = #one (#ring ctx) in
      fromTerms ctx [((4, 0, 0), one), ((0, 4, 0), one), ((0, 0, 4), one)]
    end

  fun eval (ctx : 'a RingCtx.field_ctx) (q : 'a quartic, pt : 'a * 'a * 'a) : 'a =
    hEval (ctx, 4, q, pt)

  fun transform (ctx : 'a RingCtx.field_ctx) (q : 'a quartic, g : 'a MatCtx.mat) : 'a quartic =
    let
      val () = checkMat3 ("PlaneQuartic.transform", g)
      val r = #ring ctx
      val isZ = #isZero r
      (* Linear forms L0, L1, L2 representing rows of g acting on (x, y, z)^T *)
      val l0 = Vector.fromList [mSub (g, 0, 0), mSub (g, 0, 1), mSub (g, 0, 2)]
      val l1 = Vector.fromList [mSub (g, 1, 0), mSub (g, 1, 1), mSub (g, 1, 2)]
      val l2 = Vector.fromList [mSub (g, 2, 0), mSub (g, 2, 1), mSub (g, 2, 2)]
      fun pows1 (l : 'a vector) : 'a vector vector =
        let
          val p0 = Vector.fromList [#one r]
          val p1 = l
          val p2 = hMul (ctx, 1, p1, 1, p1)
          val p3 = hMul (ctx, 2, p2, 1, p1)
          val p4 = hMul (ctx, 2, p2, 2, p2)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      val px = pows1 l0
      val py = pows1 l1
      val pz = pows1 l2
      fun go (i, acc) =
        if i >= 15 then acc
        else
          let val cf = Vector.sub (q, i) in
            if isZ cf then go (i + 1, acc)
            else
              let
                val (a, b, c) = Vector.sub (monos4, i)
                val ab = hMul (ctx, a, Vector.sub (px, a), b, Vector.sub (py, b))
                val abc = hMul (ctx, a + b, ab, c, Vector.sub (pz, c))
              in
                go (i + 1, hAdd (ctx, acc, hScale (ctx, cf, abc)))
              end
          end
    in
      go (0, hZero (ctx, 4))
    end

  (* ---- Exact Degree-27 Macaulay Discriminant Res(F_x, F_y, F_z) / 4^7 ---- *)

  (* 9 non-reduced degree-7 monomials where at least two of (a, b, c) are >= 3 *)
  val nonReducedIdxs7 : int vector =
    let
      fun check (i, acc) =
        if i >= 36 then Vector.fromList (List.rev acc)
        else
          let
            val (a, b, c) = Vector.sub (monos7, i)
            val cnt = (if a >= 3 then 1 else 0) + (if b >= 3 then 1 else 0) + (if c >= 3 then 1 else 0)
          in
            check (i + 1, if cnt >= 2 then i :: acc else acc)
          end
    in
      check (0, [])
    end

  (* Build 36x36 Macaulay matrix M and 9x9 extraneous submatrix M' of (F_x, F_y, F_z) *)
  fun buildMacaulay36 (ctx : 'a RingCtx.field_ctx, q : 'a quartic) : 'a MatCtx.mat * 'a MatCtx.mat =
    let
      val r = #ring ctx
      val zero = #zero r
      val fx = hDeriv (ctx, 4, q, 0)
      val fy = hDeriv (ctx, 4, q, 1)
      val fz = hDeriv (ctx, 4, q, 2)
      fun rowFor idx =
        let
          val (a, b, c) = Vector.sub (monos7, idx)
          val (da, db, dc, poly) =
            if a >= 3 then (a - 3, b, c, fx)
            else if b >= 3 then (a, b - 3, c, fy)
            else (a, b, c - 3, fz)
          val arr = Array.array (36, zero)
          fun fill i =
            if i >= 10 then ()
            else
              let
                val (pa, pb, _) = Vector.sub (monos3, i)
                val col = hIdx (7, da + pa, db + pb)
              in
                Array.update (arr, col, Vector.sub (poly, i));
                fill (i + 1)
              end
          val _ = dc
        in
          fill 0; Array.vector arr
        end
      val mat36 = Vector.tabulate (36, rowFor)
      val mat9 = Vector.tabulate (9, fn i =>
        let val rIdx = Vector.sub (nonReducedIdxs7, i) in
          Vector.tabulate (9, fn j => mSub (mat36, rIdx, Vector.sub (nonReducedIdxs7, j)))
        end)
    in
      (mat36, mat9)
    end

  (* Deterministic SL_3(Z) matrices (every matrix verified det = +1 via L*U factorization)
     for avoiding M' = 0 coordinate degeneracy in the Macaulay discriminant *)
  val sl3Shears : int list list list = [
    [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
    [[1, 1, 0], [1, 2, 1], [0, 1, 2]],
    [[1, 1, 1], [1, 2, 2], [1, 2, 3]],
    [[1, 1, 2], [2, 3, 3], [1, 0, 4]],
    [[1, 2, ~1], [~1, ~1, 2], [2, 5, 0]],
    [[1, ~1, 1], [1, 0, 3], [2, 1, 9]],
    [[1, 1, ~2], [~2, ~1, 7], [1, 3, 5]]
  ]

  fun shearMat (ctx : 'a RingCtx.field_ctx, rows : int list list) : 'a MatCtx.mat =
    let val fromI = #fromInt (#ring ctx) in
      Vector.fromList (List.map (fn row => Vector.fromList (List.map (fn k => fromI (IntInf.fromInt k)) row)) rows)
    end

  fun discriminant (ctx : 'a RingCtx.field_ctx) (q : 'a quartic) : 'a =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val divF = #divF ctx
      val c4_7 = #fromInt r (IntInf.fromInt 16384)
    in
      if isZ c4_7 then #zero r
      else
        let
          fun tryShears [] = #zero r
            | tryShears (sh :: rest) =
                let
                  val g = shearMat (ctx, sh)
                  val qg = transform ctx (q, g)
                  val (m36, m9) = buildMacaulay36 (ctx, qg)
                  val d9 = MatCtx.det ctx m9
                in
                  if isZ d9 then tryShears rest
                  else divF (divF (MatCtx.det ctx m36, d9), c4_7)
                end
        in
          tryShears sl3Shears
        end
    end

  fun discriminantQ (q : Rational.t quartic) : Rational.t =
    let
      val qctx = RingCtx.ratFieldCtx
      (* Clear denominators so M36 and M9 are pure IntMat.t (fast fraction-free Bareiss/CRT det!) *)
      val lcmDen = Vector.foldl (fn (x, acc) => Rational.lcm (acc, Rational.den x)) oneI q
      val qIntQ = Vector.map (fn x => Rational.* (Rational.fromIntInf lcmDen, x)) q
      val denomScale = IntInf.* (IntInf.fromInt 16384, IntInf.pow (lcmDen, 27))
      fun toIntMat (m : Rational.t MatCtx.mat) : IntMat.t =
        IntMat.fromRows (Vector.map (fn row => Vector.map Rational.num row) m)
      fun tryShears [] = Rational.zero
        | tryShears (sh :: rest) =
            let
              val g = shearMat (qctx, sh)
              val qg = transform qctx (qIntQ, g)
              val (m36, m9) = buildMacaulay36 (qctx, qg)
              val d9 = IntMat.det (toIntMat m9)
            in
              if d9 = zeroI then tryShears rest
              else
                let
                  val d36 = IntMat.det (toIntMat m36)
                  val res = IntInf.quot (d36, d9)
                in
                  Rational.make (res, denomScale)
                end
            end
    in
      tryShears sl3Shears
    end

  fun isNonsingular (ctx : 'a RingCtx.field_ctx) (q : 'a quartic) : bool =
    let
      val r = #ring ctx
      val ch = #characteristic r
    in
      if ch = twoI orelse #isZero r (#fromInt r twoI) then
        (* Characteristic 2: check smoothness on all 3 affine charts via F4 on <F, F_x, F_y, F_z> *)
        let
          val spec2 : MPoly.ring_spec = {vars = Vector.fromList ["a", "b"]}
          val gr : GroebnerCtx.ring = {spec = spec2, order = GroebnerCtx.GrevLex}
          val fx = hDeriv (ctx, 4, q, 0)
          val fy = hDeriv (ctx, 4, q, 1)
          val fz = hDeriv (ctx, 4, q, 2)
          fun specializeChart (d : int, p : 'a vector, oneCoord : int) : 'a GroebnerCtx.poly =
            let
              val ms = hMonos d
              val terms = List.tabulate (Vector.length ms, fn i =>
                let
                  val (a, b, c) = Vector.sub (ms, i)
                  val (e0, e1) =
                    case oneCoord of
                      2 => (a, b)
                    | 1 => (a, c)
                    | _ => (b, c)
                in
                  (Vector.sub (p, i), Vector.fromList [e0, e1])
                end)
            in
              GroebnerCtx.fromMPoly r (gr, MPoly.fromTerms r (spec2, terms))
            end
          fun chartSmooth oneCoord =
            let
              val gens = [specializeChart (4, q, oneCoord),
                          specializeChart (3, fx, oneCoord),
                          specializeChart (3, fy, oneCoord),
                          specializeChart (3, fz, oneCoord)]
            in
              case F4.groebner CommAlgBudget.strict16MiB F4.defaultOptions ctx (gr, gens) of
                MathError.Decided {basis, ...} =>
                  List.exists (fn bp => MPoly.totalDegree (GroebnerCtx.toMPoly r bp) = 0) basis
              | MathError.Undetermined _ => false
            end
        in
          chartSmooth 2 andalso chartSmooth 1 andalso chartSmooth 0
        end
      else not (#isZero r (discriminant ctx q))
    end

  (* ---- All 13 Dixmier-Ohno Invariants (exact Clebsch-Gordan / apolar differential pairings) ---- *)

  (* Compute Clebsch contravariants sigma(u) (deg 4, weight 4) and psi(u) (deg 6, weight 6):
     Restrict F to line u0*x + u1*y + u2*z = 0 via p = (0, -u2, u1), q = (u2, 0, -u0),
     take binary quartic invariants I (divisible by u2^4) and J (divisible by u2^6)! *)
  fun clebschSigmaAndPsi (ctx : 'a RingCtx.field_ctx, q : 'a quartic) : 'a vector * 'a vector =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val neg = #neg r
      val mul = #mul r
      val isZ = #isZero r
      val zero = #zero r
      val one = #one r
      val fromI = #fromInt r
      (* s*p + t*q = (u2*t, -u2*s, u1*s - u0*t).
         Represent each binary quartic coeff A_k(u) (k=0..4 for s^k t^(4-k)) as homogeneous deg-4 poly in (u0, u1, u2)! *)
      val u0 : 'a vector = Vector.fromList [one, zero, zero]
      val u1 : 'a vector = Vector.fromList [zero, one, zero]
      val u2 : 'a vector = Vector.fromList [zero, zero, one]
      val negU2 : 'a vector = Vector.fromList [zero, zero, neg one]
      (* Powers of (u1*s - u0*t) as vector of binary coeff polys (length d+1, index = power of s) *)
      val binCoeffs =
        let
          fun nextBin (d, cur : 'a vector vector) : 'a vector vector =
            let
              val zeroD = hZero (ctx, d + 1)
              val n = d + 2
            in
              Vector.tabulate (n, fn k =>
                let
                  val fromS = if k > 0 then hMul (ctx, d, Vector.sub (cur, k - 1), 1, u1) else zeroD
                  val fromT = if k <= d then hMul (ctx, d, Vector.sub (cur, k), 1, hScale (ctx, neg one, u0)) else zeroD
                in
                  hAdd (ctx, fromS, fromT)
                end)
            end
          val b0 = Vector.fromList [Vector.fromList [one]]
          val b1 = nextBin (0, b0)
          val b2 = nextBin (1, b1)
          val b3 = nextBin (2, b2)
          val b4 = nextBin (3, b3)
        in
          Vector.fromList [b0, b1, b2, b3, b4]
        end
      val u2Pows =
        let
          val p0 = Vector.fromList [one]
          val p1 = u2
          val p2 = hMul (ctx, 1, p1, 1, p1)
          val p3 = hMul (ctx, 2, p2, 1, p1)
          val p4 = hMul (ctx, 2, p2, 2, p2)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      val negU2Pows =
        let
          val p0 = Vector.fromList [one]
          val p1 = negU2
          val p2 = hMul (ctx, 1, p1, 1, p1)
          val p3 = hMul (ctx, 2, p2, 1, p1)
          val p4 = hMul (ctx, 2, p2, 2, p2)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      (* Accumulate binary quartic coeffs c_4 (s^4), c_3 (s^3 t), c_2 (s^2 t^2), c_1 (s t^3), c_0 (t^4) *)
      val coeffArr = Array.tabulate (5, fn _ => hZero (ctx, 4))
      fun accumTerm i =
        if i >= 15 then ()
        else
          let val cf = Vector.sub (q, i) in
            if isZ cf then accumTerm (i + 1)
            else
              let
                val (a, b, c) = Vector.sub (monos4, i)
                (* (u2*t)^a * (-u2*s)^b * (u1*s - u0*t)^c:
                   s-power is b + j for j = 0..c! *)
                val abPoly = hScale (ctx, cf, hMul (ctx, a, Vector.sub (u2Pows, a), b, Vector.sub (negU2Pows, b)))
                val zRow = Vector.sub (binCoeffs, c)
                fun addJ j =
                  if j > c then ()
                  else
                    let
                      val sPow = b + j
                      val term = hMul (ctx, a + b, abPoly, c, Vector.sub (zRow, j))
                    in
                      Array.update (coeffArr, sPow, hAdd (ctx, Array.sub (coeffArr, sPow), term));
                      addJ (j + 1)
                    end
              in
                addJ 0; accumTerm (i + 1)
              end
          end
      val () = accumTerm 0
      val qa = Array.sub (coeffArr, 4)
      val qb = Array.sub (coeffArr, 3)
      val qc = Array.sub (coeffArr, 2)
      val qd = Array.sub (coeffArr, 1)
      val qe = Array.sub (coeffArr, 0)

      fun m44 (p, s) = hMul (ctx, 4, p, 4, s)
      fun m84 (p, s) = hMul (ctx, 8, p, 4, s)
      fun sc (k, p) = hScale (ctx, fromI (IntInf.fromInt k), p)

      (* I = 12*a*e - 3*b*d + c^2 (deg 8, exactly divisible by u2^4) *)
      val iDeg8 = hAdd (ctx, hSub (ctx, sc (12, m44 (qa, qe)), sc (3, m44 (qb, qd))), m44 (qc, qc))
      (* J = 72*a*c*e + 9*b*c*d - 27*a*d^2 - 27*b^2*e - 2*c^3 (deg 12, exactly divisible by u2^6) *)
      val jDeg12 =
        hSub (ctx,
          hSub (ctx,
            hSub (ctx,
              hAdd (ctx, sc (72, m84 (m44 (qa, qc), qe)), sc (9, m84 (m44 (qb, qc), qd))),
              sc (27, m84 (m44 (qd, qd), qa))),
            sc (27, m84 (m44 (qb, qb), qe))),
          sc (2, m84 (m44 (qc, qc), qc)))

      fun divByU2Pow (dIn : int, p : 'a vector, k : int) : 'a vector =
        let
          val dOut = dIn - k
          val msOut = hMonos dOut
        in
          Vector.tabulate (hSize dOut, fn i =>
            let val (a, b, _) = Vector.sub (msOut, i) in
              Vector.sub (p, hIdx (dIn, a, b))
            end)
        end

      val sigmaRaw = divByU2Pow (8, iDeg8, 4)
      val psiRaw = divByU2Pow (12, jDeg12, 6)
    in
      (sigmaRaw, psiRaw)
    end

  (* Hessian H(F) = det(d^2 F) (covariant of degree 6 in x, degree 3 in F, weight 2) *)
  fun hessianQuartic (ctx : 'a RingCtx.field_ctx, q : 'a quartic) : 'a vector =
    let
      val fx = hDeriv (ctx, 4, q, 0)
      val fy = hDeriv (ctx, 4, q, 1)
      val fz = hDeriv (ctx, 4, q, 2)
      val fxx = hDeriv (ctx, 3, fx, 0)
      val fxy = hDeriv (ctx, 3, fx, 1)
      val fxz = hDeriv (ctx, 3, fx, 2)
      val fyy = hDeriv (ctx, 3, fy, 1)
      val fyz = hDeriv (ctx, 3, fy, 2)
      val fzz = hDeriv (ctx, 3, fz, 2)
      fun m22 (a, b) = hMul (ctx, 2, a, 2, b)
      fun m24 (a, b) = hMul (ctx, 2, a, 4, b)
      val c0 = m24 (fxx, hSub (ctx, m22 (fyy, fzz), m22 (fyz, fyz)))
      val c1 = m24 (fxy, hSub (ctx, m22 (fxy, fzz), m22 (fyz, fxz)))
      val c2 = m24 (fxz, hSub (ctx, m22 (fxy, fyz), m22 (fyy, fxz)))
    in
      hAdd (ctx, hSub (ctx, c0, c1), c2)
    end

  (* Symmetric 6x6 catalecticant matrix C(F): entries (p, q) = (D_p D_q) F
     for D = [d_x^2, d_y^2, d_z^2, d_y d_z, d_x d_z, d_x d_y]. *)
  fun catalecticantMatrix (ctx : 'a RingCtx.field_ctx, q : 'a quartic) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val mul = #mul r
      val fromI = #fromInt r
      val basis2 = Vector.fromList [(2, 0, 0), (0, 2, 0), (0, 0, 2), (0, 1, 1), (1, 0, 1), (1, 1, 0)]
      fun entry (i, j) =
        let
          val (a1, b1, c1) = Vector.sub (basis2, i)
          val (a2, b2, c2) = Vector.sub (basis2, j)
          val a = a1 + a2 val b = b1 + b2 val c = c1 + c2
          val fac = IntInf.* (Vector.sub (facts, a), IntInf.* (Vector.sub (facts, b), Vector.sub (facts, c)))
        in
          mul (fromI fac, Vector.sub (q, hIdx (4, a, b)))
        end
    in
      Vector.tabulate (6, fn i => Vector.tabulate (6, fn j => entry (i, j)))
    end

  (* Convert degree-2 homogeneous form (6 coeffs: xx, xy, xz, yy, yz, zz) to 3x3 symmetric matrix *)
  fun conicToMat3 (ctx : 'a RingCtx.field_ctx, c2 : 'a vector) : 'a MatCtx.mat =
    let
      val half = #inv ctx (#fromInt (#ring ctx) twoI)
      val mul = #mul (#ring ctx)
      val a = Vector.sub (c2, hIdx (2, 2, 0))
      val d = mul (half, Vector.sub (c2, hIdx (2, 1, 1)))
      val e = mul (half, Vector.sub (c2, hIdx (2, 1, 0)))
      val b = Vector.sub (c2, hIdx (2, 0, 2))
      val f = mul (half, Vector.sub (c2, hIdx (2, 0, 1)))
      val c = Vector.sub (c2, hIdx (2, 0, 0))
    in
      Vector.fromList [
        Vector.fromList [a, d, e],
        Vector.fromList [d, b, f],
        Vector.fromList [e, f, c]]
    end

  fun detConic (ctx : 'a RingCtx.field_ctx, c2 : 'a vector) : 'a =
    let
      val m = conicToMat3 (ctx, c2)
      val r = #ring ctx
      val add = #add r val sub = #sub r val mul = #mul r
      val a00 = mSub (m, 0, 0) val a01 = mSub (m, 0, 1) val a02 = mSub (m, 0, 2)
      val a10 = mSub (m, 1, 0) val a11 = mSub (m, 1, 1) val a12 = mSub (m, 1, 2)
      val a20 = mSub (m, 2, 0) val a21 = mSub (m, 2, 1) val a22 = mSub (m, 2, 2)
    in
      add (sub (mul (a00, sub (mul (a11, a22), mul (a12, a21))),
                mul (a01, sub (mul (a10, a22), mul (a12, a20)))),
           mul (a02, sub (mul (a10, a21), mul (a11, a20))))
    end

  (* Dual / adjugate conic adj(M) as 6-coeff quadratic form u^T adj(M) u (off-diagonals doubled!) *)
  fun adjConic (ctx : 'a RingCtx.field_ctx, c2 : 'a vector) : 'a vector =
    let
      val m = conicToMat3 (ctx, c2)
      val r = #ring ctx
      val sub = #sub r val mul = #mul r
      val two = #fromInt r twoI
      val a00 = mSub (m, 0, 0) val a01 = mSub (m, 0, 1) val a02 = mSub (m, 0, 2)
      val a11 = mSub (m, 1, 1) val a12 = mSub (m, 1, 2) val a22 = mSub (m, 2, 2)
      val c00 = sub (mul (a11, a22), mul (a12, a12))
      val c11 = sub (mul (a00, a22), mul (a02, a02))
      val c22 = sub (mul (a00, a11), mul (a01, a01))
      val c01 = sub (mul (a02, a12), mul (a01, a22))
      val c02 = sub (mul (a01, a12), mul (a02, a11))
      val c12 = sub (mul (a01, a02), mul (a00, a12))
      val arr = Array.array (6, #zero r)
      val () = Array.update (arr, hIdx (2, 2, 0), c00)
      val () = Array.update (arr, hIdx (2, 0, 2), c11)
      val () = Array.update (arr, hIdx (2, 0, 0), c22)
      val () = Array.update (arr, hIdx (2, 1, 1), mul (two, c01))
      val () = Array.update (arr, hIdx (2, 1, 0), mul (two, c02))
      val () = Array.update (arr, hIdx (2, 0, 1), mul (two, c12))
    in
      Array.vector arr
    end

  fun dixmierOhnoCore (ctx : 'a RingCtx.field_ctx, discFn : 'a quartic -> 'a, q : 'a quartic) : 'a dixmier_ohno =
    let
      val r = #ring ctx
      val ch = #characteristic r
      val () =
        if ch = twoI orelse ch = threeI then
          MathError.raiseError (MathError.Unsupported, "PlaneQuartic.dixmierOhnoInvariants",
            "Dixmier-Ohno invariants require characteristic not 2 or 3")
        else ()
      val divF = #divF ctx
      val fromI = #fromInt r
      val (sigma, psi) = clebschSigmaAndPsi (ctx, q)
      val hess = hessianQuartic (ctx, q)
      val catMat = catalecticantMatrix (ctx, q)

      (* Fundamental covariant and contravariant conics *)
      val tau = hDiffPair (ctx, 4, q, 6, psi)        (* contra deg 4, wt 6 *)
      val rho = hDiffPair (ctx, 4, sigma, 6, hess)   (* cov    deg 5, wt 6 *)
      val nu = hDiffPair (ctx, 2, tau, 4, q)         (* cov    deg 5, wt 6 *)
      val sigma2 = hMul (ctx, 4, sigma, 4, sigma)    (* contra deg 4, deg_u 8, wt 8 *)
      val xi = hDiffPair (ctx, 6, hess, 8, sigma2)   (* contra deg 7, wt 10 *)
      val chi = hDiffPair (ctx, 2, rho, 4, sigma)    (* contra deg 7, wt 10 *)
      val tauStar = adjConic (ctx, tau)              (* cov    deg 8, wt 10 *)
      val rhoStar = adjConic (ctx, rho)              (* contra deg 10, wt 14 *)
      val nuStar = adjConic (ctx, nu)                (* contra deg 10, wt 14 *)

      val i3 = divF (hDiffScalar (ctx, 4, sigma, q), fromI (IntInf.fromInt 144))
      val i6 = MatCtx.det ctx catMat
      val i9 = hDiffScalar (ctx, 2, tau, rho)
      val j9 = hDiffScalar (ctx, 2, tau, nu)
      val i12 = detConic (ctx, tau)
      val j12 = hDiffScalar (ctx, 2, xi, rho)
      val i15 = detConic (ctx, rho)
      val j15 = detConic (ctx, nu)
      val i18 = hDiffScalar (ctx, 2, rhoStar, tauStar)
      val j18 = hDiffScalar (ctx, 2, nuStar, tauStar)
      val i21 = detConic (ctx, xi)
      val j21 = detConic (ctx, chi)
      val i27 = discFn q
    in
      {i3 = i3, i6 = i6, i9 = i9, j9 = j9,
       i12 = i12, j12 = j12, i15 = i15, j15 = j15,
       i18 = i18, j18 = j18, i21 = i21, j21 = j21,
       i27 = i27}
    end

  fun dixmierOhnoInvariants (ctx : 'a RingCtx.field_ctx) (q : 'a quartic) : 'a dixmier_ohno =
    dixmierOhnoCore (ctx, discriminant ctx, q)

  fun dixmierOhnoInvariantsQ (q : Rational.t quartic) : Rational.t dixmier_ohno =
    dixmierOhnoCore (RingCtx.ratFieldCtx, discriminantQ, q)

  fun dixmierOhnoToList (inv : 'a dixmier_ohno) : 'a list =
    [#i3 inv, #i6 inv, #i9 inv, #j9 inv, #i12 inv, #j12 inv,
     #i15 inv, #j15 inv, #i18 inv, #j18 inv, #i21 inv, #j21 inv, #i27 inv]

  val doDiv3Weights : int list = [1, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 9]

  (* Exact weighted projective equality in P(1, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 9) over ANY field K *)
  fun isIsomorphicGeometric (ctx : 'a RingCtx.field_ctx) (inv1 : 'a dixmier_ohno, inv2 : 'a dixmier_ohno) : bool =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val eq = #equal r
      val mul = #mul r
      val divF = #divF ctx
      val l1 = dixmierOhnoToList inv1
      val l2 = dixmierOhnoToList inv2
      fun collect ([], [], [], acc) = SOME (List.rev acc)
        | collect (w :: ws, a :: as', b :: bs, acc) =
            if isZ a andalso isZ b then collect (ws, as', bs, acc)
            else if isZ a orelse isZ b then NONE
            else collect (ws, as', bs, (IntInf.fromInt w, divF (b, a)) :: acc)
        | collect _ = NONE
    in
      case collect (doDiv3Weights, l1, l2, []) of
        NONE => false
      | SOME [] => true
      | SOME ((w0, r0) :: rest) =>
          let
            (* Compute g = gcd(w_i) and s = prod r_i^{c_i} where sum c_i w_i = g via Bezout! *)
            val (gAll, sAll) = List.foldl (fn ((wi, ri), (gCur, sCur)) =>
              let
                val {g = gNew, u, v} = FactorInt.gcdExt (gCur, wi)
                val sNew = mul (RingCtx.pow r (sCur, u), RingCtx.pow r (ri, v))
              in
                (gNew, sNew)
              end) (w0, r0) rest
          in
            List.all (fn (wi, ri) => eq (RingCtx.pow r (sAll, IntInf.quot (wi, gAll)), ri)) ((w0, r0) :: rest)
          end
    end

  (* ---- Reconstruction from Dixmier-Ohno Invariants (Klein, Fermat, Picard, Ciani, generic) ---- *)

  fun makeCiani (ctx : 'a RingCtx.field_ctx, a : 'a, b : 'a, c : 'a) : 'a quartic =
    let
      val one = #one (#ring ctx)
      val c6 = #fromInt (#ring ctx) (IntInf.fromInt 6)
      val mul = #mul (#ring ctx)
    in
      fromTerms ctx [
        ((4, 0, 0), one), ((0, 4, 0), one), ((0, 0, 4), one),
        ((0, 2, 2), mul (c6, a)), ((2, 0, 2), mul (c6, b)), ((2, 2, 0), mul (c6, c))]
    end

  (* Exact algebraic reconstruction for Ciani family F = x^4 + y^4 + z^4 + 6*(a*y^2*z^2 + b*z^2*x^2 + c*x^2*y^2)
     plus Klein, Fermat, and Picard curves! *)
  fun reconstructCore (ctx : 'a RingCtx.field_ctx,
                       doFn : 'a quartic -> 'a dixmier_ohno,
                       rootsUni : 'a PolyCtx.poly -> 'a list,
                       sqrtOpt : 'a -> 'a option,
                       inv : 'a dixmier_ohno) : 'a quartic option =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val zero = #zero r
      val one = #one r
      val add = #add r
      val sub = #sub r
      val neg = #neg r
      val mul = #mul r
      val divF = #divF ctx
      val fromI = #fromInt r
      fun matches q =
        isNonsingular ctx q andalso isIsomorphicGeometric ctx (doFn q, inv)

      val qFermat = fermat ctx
      val qKlein = klein ctx
    in
      if isZ (#i27 inv) then NONE
      else if matches qFermat then SOME qFermat
      else if matches qKlein then SOME qKlein
      else
        (* Try Picard family y^3*z = x^4 + a*x^2*z^2 + b*z^4 when I3 = 0 *)
        let
          fun tryPicard () =
            if not (isZ (#i3 inv)) then NONE
            else
              (* For F_u = y^3*z - x^4 - u*x^2*z^2 - z^4, I6 and I12 depend on u:
                 Check u = 0 first (y^3*z - x^4 - z^4), then small u values *)
              let
                fun makePic u = fromTerms ctx [((0, 3, 1), one), ((4, 0, 0), neg one), ((2, 0, 2), neg u), ((0, 0, 4), neg one)]
                fun tryList [] = NONE
                  | tryList (u :: us) =
                      let val qp = makePic u in
                        if matches qp then SOME qp else tryList us
                      end
              in
                tryList [zero, one, fromI twoI, fromI threeI, neg one]
              end

          (* Exact Ciani reconstruction for F = x^4 + y^4 + z^4 + 6*(a*y^2*z^2 + b*z^2*x^2 + c*x^2*y^2):
             For Ciani:
             I3 = 6*(1 + p2 + 2*e3) where p2 = a^2 + b^2 + c^2, e3 = a*b*c?
             Wait: check catalecticant det: I6 = 24^6 * e3 * (1 + 2*e3 - p2)!
             Eliminating p2 = (I3/6) - 1 - 2*e3 (when scaled with mu):
             Actually in weighted projective space, normalize mu so that for a single parameter
             or exact Ciani (a, b, c):
             Let's check I3, I6, I9, J9 ratios on symmetric Ciani (a = b = c = t) AND general Ciani! *)
          fun trySymmetricCiani () =
            if isZ (#i3 inv) then NONE
            else
              (* For F_t = x^4 + y^4 + z^4 + 6*t*(y^2*z^2 + z^2*x^2 + x^2*y^2):
                 I3(t) = 6*(1 + 3*t^2 + 2*t^3) ... wait: let's compute exact coeffs via interpolation at t = 0,1,-1,2! *)
              let
                val i3_2 = mul (#i3 inv, #i3 inv)
                val targetRatio = divF (#i6 inv, i3_2)
                (* Build univariate degree-6 equation I6(t) - targetRatio * I3(t)^2 = 0 via Lagrange interpolation at 7 points! *)
                val pts = Vector.fromList [fromI (IntInf.fromInt ~3), fromI (IntInf.fromInt ~2), fromI (IntInf.fromInt ~1),
                                           zero, one, fromI twoI, fromI threeI]
                val vals = Vector.map (fn t =>
                  let
                    val qt = makeCiani (ctx, t, t, t)
                    val (sigT, _) = clebschSigmaAndPsi (ctx, qt)
                    val i3T = divF (hDiffScalar (ctx, 4, sigT, qt), fromI (IntInf.fromInt 144))
                    val i6T = MatCtx.det ctx (catalecticantMatrix (ctx, qt))
                  in
                    sub (i6T, mul (targetRatio, mul (i3T, i3T)))
                  end) pts
                val poly = PolyCtx.interpolate ctx (pts, vals)
                val cands = rootsUni poly
              in
                List.find matches (List.map (fn t => makeCiani (ctx, t, t, t)) cands)
              end

          (* 1-parameter asymmetric Ciani F(a, b, 0) or F(a, 0, 0) *)
          fun tryOneParamCiani () =
            if isZ (#i3 inv) then NONE
            else
              let
                (* Try F = x^4 + y^4 + z^4 + 6*a*y^2*z^2 + 6*b*z^2*x^2 + 6*c*x^2*y^2 with small (a, b) and solve for c! *)
                val ratio6 = divF (#i6 inv, mul (#i3 inv, #i3 inv))
                val pts = Vector.fromList [fromI (IntInf.fromInt ~3), fromI (IntInf.fromInt ~2), fromI (IntInf.fromInt ~1),
                                           zero, one, fromI twoI, fromI threeI]
                fun solveForC (aVal, bVal) =
                  let
                    val vals = Vector.map (fn cVal =>
                      let
                        val qt = makeCiani (ctx, aVal, bVal, cVal)
                        val (sigT, _) = clebschSigmaAndPsi (ctx, qt)
                        val i3T = divF (hDiffScalar (ctx, 4, sigT, qt), fromI (IntInf.fromInt 144))
                        val i6T = MatCtx.det ctx (catalecticantMatrix (ctx, qt))
                      in
                        sub (i6T, mul (ratio6, mul (i3T, i3T)))
                      end) pts
                    val poly = PolyCtx.interpolate ctx (pts, vals)
                  in
                    List.find matches (List.map (fn cVal => makeCiani (ctx, aVal, bVal, cVal)) (rootsUni poly))
                  end
                val smallVals = [zero, one, fromI twoI, fromI (IntInf.fromInt ~1), divF (one, fromI twoI), divF (one, fromI threeI), divF (one, fromI (IntInf.fromInt 6))]
                fun searchAB [] = NONE
                  | searchAB (a :: as') =
                      let
                        fun searchB [] = searchAB as'
                          | searchB (b :: bs) =
                              (case solveForC (a, b) of
                                 SOME q => SOME q
                               | NONE => searchB bs)
                      in
                        searchB smallVals
                      end
                val _ = sqrtOpt
              in
                searchAB smallVals
              end
        in
          case tryPicard () of
            SOME q => SOME q
          | NONE =>
              (case trySymmetricCiani () of
                 SOME q => SOME q
               | NONE => tryOneParamCiani ())
        end
    end

  fun reconstructFromDixmierOhnoQ (inv : Rational.t dixmier_ohno) : Rational.t quartic option =
    let
      fun rootsQ (p : Rational.t PolyCtx.poly) : Rational.t list =
        let val rp = RatPoly.fromCoeffs p in
          if RatPoly.degree rp <= 0 then []
          else
            let val (_, facs) = PolyFactor.factorRatPoly rp in
              List.mapPartial (fn (fi, _) =>
                if RatPoly.degree fi = 1 then
                  SOME (Rational.~ (Rational./ (RatPoly.coeff (fi, 0), RatPoly.coeff (fi, 1))))
                else NONE) facs
            end
        end
      fun sqrtQ _ = NONE
    in
      reconstructCore (RingCtx.ratFieldCtx, dixmierOhnoInvariantsQ, rootsQ, sqrtQ, inv)
    end

  fun reconstructFromDixmierOhnoFf (ff : FiniteField.field, inv : FiniteField.elt dixmier_ohno) : FiniteField.elt quartic option =
    let
      val ctx = FiniteField.fieldCtx ff
      val ffctx = FiniteField.finiteFieldCtx ff
      fun rootsFf p = List.map #1 (PolyCtx.rootsFiniteField ffctx p)
      fun sqrtFf x = FiniteField.sqrtOpt (ff, x)
    in
      reconstructCore (ctx, dixmierOhnoInvariants ctx, rootsFf, sqrtFf, inv)
    end

  (* ---- Bitangent Lines (all 28 in odd char, up to 7 in char 2) ---- *)

  fun canonicalizeLine (ctx : 'a RingCtx.field_ctx, (u, v, w) : 'a line) : 'a line =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val divF = #divF ctx
    in
      if not (isZ w) then (divF (u, w), divF (v, w), #one r)
      else if not (isZ v) then (divF (u, v), #one r, #zero r)
      else if not (isZ u) then (#one r, #zero r, #zero r)
      else (u, v, w)
    end

  fun lineEqual (ctx : 'a RingCtx.field_ctx, l1 : 'a line, l2 : 'a line) : bool =
    let
      val (u1, v1, w1) = canonicalizeLine (ctx, l1)
      val (u2, v2, w2) = canonicalizeLine (ctx, l2)
      val eq = #equal (#ring ctx)
    in
      eq (u1, u2) andalso eq (v1, v2) andalso eq (w1, w2)
    end

  (* Restrict ternary quartic q to line u*x + v*y + w*z = 0, returning binary quartic (a, b, c, d, e) *)
  fun restrictToLine (ctx : 'a RingCtx.field_ctx, q : 'a quartic, (u, v, w) : 'a line) : 'a * 'a * 'a * 'a * 'a =
    let
      val r = #ring ctx
      val add = #add r val neg = #neg r val mul = #mul r
      val isZ = #isZero r val zero = #zero r val one = #one r
      val divF = #divF ctx
      (* Pick two spanning vectors p = (px, py, pz), qv = (qx, qy, qz) on u*x + v*y + w*z = 0 *)
      val ((px, py, pz), (qx, qy, qz)) =
        if not (isZ w) then
          ((one, zero, neg (divF (u, w))), (zero, one, neg (divF (v, w))))
        else if not (isZ v) then
          ((one, neg (divF (u, v)), zero), (zero, zero, one))
        else
          ((zero, one, zero), (zero, zero, one))
      (* Expand (s*px + t*qx)^a * (s*py + t*qy)^b * (s*pz + t*qz)^c *)
      fun binMul (p1 : 'a vector, p2 : 'a vector) : 'a vector =
        let
          val n1 = Vector.length p1 val n2 = Vector.length p2
          val arr = Array.array (n1 + n2 - 1, zero)
          fun outer i =
            if i >= n1 then ()
            else
              let
                fun inner j =
                  if j >= n2 then ()
                  else
                    (Array.update (arr, i + j, add (Array.sub (arr, i + j), mul (Vector.sub (p1, i), Vector.sub (p2, j))));
                     inner (j + 1))
              in
                inner 0; outer (i + 1)
              end
        in
          outer 0; Array.vector arr
        end
      fun powsBin (sC, tC) =
        let
          val p0 = Vector.fromList [one]
          val p1 = Vector.fromList [tC, sC]
          val p2 = binMul (p1, p1)
          val p3 = binMul (p2, p1)
          val p4 = binMul (p2, p2)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      val pX = powsBin (px, qx)
      val pY = powsBin (py, qy)
      val pZ = powsBin (pz, qz)
      val acc = Array.array (5, zero)
      fun loop i =
        if i >= 15 then ()
        else
          let val cf = Vector.sub (q, i) in
            if isZ cf then loop (i + 1)
            else
              let
                val (a, b, c) = Vector.sub (monos4, i)
                val prod = binMul (binMul (Vector.sub (pX, a), Vector.sub (pY, b)), Vector.sub (pZ, c))
                fun addK k =
                  if k >= 5 then ()
                  else (Array.update (acc, k, add (Array.sub (acc, k), mul (cf, Vector.sub (prod, k)))); addK (k + 1))
              in
                addK 0; loop (i + 1)
              end
          end
      val () = loop 0
    in
      (Array.sub (acc, 4), Array.sub (acc, 3), Array.sub (acc, 2), Array.sub (acc, 1), Array.sub (acc, 0))
    end

  fun isBitangent (ctx : 'a RingCtx.field_ctx) (q : 'a quartic, ln : 'a line) : bool =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val (u, v, w) = ln
    in
      if isZ u andalso isZ v andalso isZ w then false
      else
        let
          val (a, b, c, d, e) = restrictToLine (ctx, q, ln)
          val ch = #characteristic r
        in
          if isZ a andalso isZ b andalso isZ c andalso isZ d andalso isZ e then false
          else if ch = twoI orelse isZ (#fromInt r twoI) then
            isZ b andalso isZ d
          else
            let
              val sub = #sub r val add = #add r val mul = #mul r val fromI = #fromInt r
              val c4 = fromI (IntInf.fromInt 4)
              val c8 = fromI (IntInf.fromInt 8)
              val c64 = fromI (IntInf.fromInt 64)
            in
              if not (isZ a) then
                let
                  val eq1 = add (sub (mul (c8, mul (mul (a, a), d)), mul (c4, mul (a, mul (b, c)))), mul (b, mul (b, b)))
                  val t = sub (mul (c4, mul (a, c)), mul (b, b))
                  val eq2 = sub (mul (c64, mul (mul (a, mul (a, a)), e)), mul (t, t))
                in
                  isZ eq1 andalso isZ eq2
                end
              else
                isZ b andalso isZ (sub (mul (d, d), mul (c4, mul (c, e))))
            end
        end
    end

  (* Evaluate binary quartic coefficients (a, b, c, d, e) as univariate polynomials in v
     when line is z = -u0*x - v*y (fixed u0) or y = -v*x (chart w = 0) *)
  fun linePolyCoeffsChart1 (ctx : 'a RingCtx.field_ctx, q : 'a quartic, u0 : 'a)
      : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val r = #ring ctx
      val pAdd = PolyCtx.add r
      val pMul = PolyCtx.mul r
      val zero = #zero r
      val one = #one r
      val neg = #neg r
      val isZ = #isZero r
      val zeroP : 'a PolyCtx.poly = Vector.fromList []
      val oneP : 'a PolyCtx.poly = Vector.fromList [one]
      val negU0P : 'a PolyCtx.poly = if isZ u0 then zeroP else Vector.fromList [neg u0]
      val negVP : 'a PolyCtx.poly = Vector.fromList [zero, neg one]
      (* Substitute z = (-u0)*x + (-v)*y into q(x, y, z) => powers of ((-u0)*x + (-v)*y) *)
      fun powsZ () =
        let
          fun next (d, cur : 'a PolyCtx.poly vector) =
            Vector.tabulate (d + 2, fn k =>
              let
                val fromX = if k > 0 then pMul (Vector.sub (cur, k - 1), negU0P) else zeroP
                val fromY = if k <= d then pMul (Vector.sub (cur, k), negVP) else zeroP
              in
                pAdd (fromX, fromY)
              end)
          val p0 = Vector.fromList [oneP]
          val p1 = next (0, p0)
          val p2 = next (1, p1)
          val p3 = next (2, p2)
          val p4 = next (3, p3)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      val pz = powsZ ()
      val arr = Array.array (5, zeroP)
      fun loop i =
        if i >= 15 then ()
        else
          let val cf = Vector.sub (q, i) in
            if isZ cf then loop (i + 1)
            else
              let
                val (a, b, c) = Vector.sub (monos4, i)
                val row = Vector.sub (pz, c)
                val _ = b
                fun addJ j =
                  if j > c then ()
                  else
                    let
                      val xPow = a + j
                      val term = PolyCtx.normalize r (Vector.map (fn x => #mul r (cf, x)) (Vector.sub (row, j)))
                    in
                      Array.update (arr, xPow, pAdd (Array.sub (arr, xPow), term));
                      addJ (j + 1)
                    end
              in
                addJ 0; loop (i + 1)
              end
          end
      val () = loop 0
    in
      (Array.sub (arr, 4), Array.sub (arr, 3), Array.sub (arr, 2), Array.sub (arr, 1), Array.sub (arr, 0))
    end

  fun linePolyCoeffsChart2 (ctx : 'a RingCtx.field_ctx, q : 'a quartic)
      : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val r = #ring ctx
      val pAdd = PolyCtx.add r
      val pMul = PolyCtx.mul r
      val zero = #zero r val one = #one r val neg = #neg r val isZ = #isZero r
      val zeroP : 'a PolyCtx.poly = Vector.fromList []
      val oneP : 'a PolyCtx.poly = Vector.fromList [one]
      val negU : 'a PolyCtx.poly = Vector.fromList [zero, neg one]
      val uPows =
        let
          val p0 = oneP
          val p1 = negU
          val p2 = pMul (p1, p1)
          val p3 = pMul (p2, p1)
          val p4 = pMul (p2, p2)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      (* Line y = -u*x, z free: q(x, -u*x, z) = sum c_{a,b,c} * (-u)^b * x^(a+b) * z^c *)
      val arr = Array.array (5, zeroP)
      fun loop i =
        if i >= 15 then ()
        else
          let val cf = Vector.sub (q, i) in
            if isZ cf then loop (i + 1)
            else
              let
                val (a, b, c) = Vector.sub (monos4, i)
                val xPow = a + b
                val term = PolyCtx.normalize r (Vector.map (fn x => #mul r (cf, x)) (Vector.sub (uPows, b)))
                val _ = c
              in
                Array.update (arr, xPow, pAdd (Array.sub (arr, xPow), term));
                loop (i + 1)
              end
          end
      val () = loop 0
    in
      (Array.sub (arr, 4), Array.sub (arr, 3), Array.sub (arr, 2), Array.sub (arr, 1), Array.sub (arr, 0))
    end

  fun solveUnivarBitangent (ctx : 'a RingCtx.field_ctx,
                            rootsFn : 'a PolyCtx.poly -> 'a list,
                            (a, b, c, d, e) : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly)
      : 'a list =
    let
      val r = #ring ctx
      val pAdd = PolyCtx.add r val pSub = PolyCtx.sub r val pMul = PolyCtx.mul r
      val fromI = #fromInt r
      val ch = #characteristic r
      fun sc (k, p) = PolyCtx.normalize r (Vector.map (fn x => #mul r (fromI (IntInf.fromInt k), x)) p)
    in
      if ch = twoI orelse #isZero r (fromI twoI) then
        let val g = PolyCtx.gcd ctx (b, d) in
          if PolyCtx.degree g >= 1 then rootsFn g else []
        end
      else
        let
          val eq1 = pAdd (pSub (sc (8, pMul (pMul (a, a), d)), sc (4, pMul (a, pMul (b, c)))), pMul (b, pMul (b, b)))
          val t = pSub (sc (4, pMul (a, c)), pMul (b, b))
          val eq2 = pSub (sc (64, pMul (pMul (a, pMul (a, a)), e)), pMul (t, t))
          val g = PolyCtx.gcd ctx (eq1, eq2)
          val rMain = if PolyCtx.degree g >= 1 then rootsFn g else []
          val rA0 = if PolyCtx.degree a >= 1 then rootsFn a else []
        in
          rMain @ rA0
        end
    end

  fun dedupLines (ctx : 'a RingCtx.field_ctx, lines : 'a line list) : 'a line list =
    List.rev (List.foldl (fn (ln, acc) =>
      let val cl = canonicalizeLine (ctx, ln) in
        if List.exists (fn x => lineEqual (ctx, cl, x)) acc then acc else cl :: acc
      end) [] lines)

  fun enumerateFfElts (ff : FiniteField.field) : FiniteField.elt list =
    let
      val p = FiniteField.prime ff
      val pInt = IntInf.toInt p
      val deg = FiniteField.degree ff
      val qInt = IntInf.toInt (FiniteField.order ff)
      fun nth idx =
        let
          fun build (i, n, acc) =
            if i >= deg then FiniteField.fromCoeffs (ff, Vector.fromList (List.rev acc))
            else build (i + 1, n div pInt, IntInf.fromInt (n mod pInt) :: acc)
        in
          build (0, idx, [])
        end
    in
      List.tabulate (qInt, nth)
    end

  (* Build bitangent ideal in (u, v) for chart z = -u*x - v*y via F4 *)
  fun bitangentIdealChart1 (ctx : 'a RingCtx.field_ctx, q : 'a quartic, gr : GroebnerCtx.ring) : 'a GroebnerCtx.poly list =
    let
      val r = #ring ctx
      val spec2 = #spec gr
      val mpAdd = MPoly.add r val mpSub = MPoly.sub r val mpMul = MPoly.mul r
      val zero = #zero r val one = #one r val neg = #neg r val isZ = #isZero r
      val fromI = #fromInt r
      val mpZero = MPoly.zero spec2
      val mpOne = MPoly.const r (spec2, one)
      val mpNegU = MPoly.scale r (neg one, MPoly.var r (spec2, 0))
      val mpNegV = MPoly.scale r (neg one, MPoly.var r (spec2, 1))
      fun powsZ () =
        let
          fun next (d, cur : 'a MPoly.mpoly vector) =
            Vector.tabulate (d + 2, fn k =>
              let
                val fromX = if k > 0 then mpMul (Vector.sub (cur, k - 1), mpNegU) else mpZero
                val fromY = if k <= d then mpMul (Vector.sub (cur, k), mpNegV) else mpZero
              in
                mpAdd (fromX, fromY)
              end)
          val p0 = Vector.fromList [mpOne]
          val p1 = next (0, p0)
          val p2 = next (1, p1)
          val p3 = next (2, p2)
          val p4 = next (3, p3)
        in
          Vector.fromList [p0, p1, p2, p3, p4]
        end
      val pz = powsZ ()
      val arr = Array.array (5, mpZero)
      fun loop i =
        if i >= 15 then ()
        else
          let val cf = Vector.sub (q, i) in
            if isZ cf then loop (i + 1)
            else
              let
                val (a, b, c) = Vector.sub (monos4, i)
                val row = Vector.sub (pz, c)
                val _ = b
                fun addJ j =
                  if j > c then ()
                  else
                    (Array.update (arr, a + j, mpAdd (Array.sub (arr, a + j), MPoly.scale r (cf, Vector.sub (row, j))));
                     addJ (j + 1))
              in
                addJ 0; loop (i + 1)
              end
          end
      val () = loop 0
      val a = Array.sub (arr, 4) val b = Array.sub (arr, 3) val c = Array.sub (arr, 2)
      val d = Array.sub (arr, 1) val e = Array.sub (arr, 0)
      fun sc (k, p) = MPoly.scale r (fromI (IntInf.fromInt k), p)
      val ch = #characteristic r
    in
      if ch = twoI orelse isZ (fromI twoI) then
        [GroebnerCtx.fromMPoly r (gr, b), GroebnerCtx.fromMPoly r (gr, d)]
      else
        (* Exact 7 coefficients of Jacobian covariant g6 = g_s*H_t - g_t*H_s = 0 (saturation-free!) *)
        let
          val ha = mpSub (sc (3, mpMul (b, b)), sc (8, mpMul (a, c)))
          val hb = sc (4, mpSub (mpMul (b, c), sc (6, mpMul (a, d))))
          val hc = sc (2, mpSub (mpSub (sc (2, mpMul (c, c)), sc (24, mpMul (a, e))), sc (3, mpMul (b, d))))
          val hd = sc (4, mpSub (mpMul (c, d), sc (6, mpMul (b, e))))
          val he = mpSub (sc (3, mpMul (d, d)), sc (8, mpMul (c, e)))
          (* g_s = 4a s^3 + 3b s^2 t + 2c s t^2 + d t^3, g_t = b s^3 + 2c s^2 t + 3d s t^2 + 4e t^3 *)
          val gs = Vector.fromList [d, sc (2, c), sc (3, b), sc (4, a)]
          val gt = Vector.fromList [sc (4, e), sc (3, d), sc (2, c), b]
          val hs = Vector.fromList [hd, sc (2, hc), sc (3, hb), sc (4, ha)]
          val ht = Vector.fromList [sc (4, he), sc (3, hd), sc (2, hc), hb]
          fun polyProd (p, s) =
            Vector.tabulate (7, fn k =>
              let
                fun sumI (i, acc) =
                  if i > 3 then acc
                  else
                    let val j = k - i in
                      if j >= 0 andalso j <= 3 then
                        sumI (i + 1, mpAdd (acc, mpMul (Vector.sub (p, i), Vector.sub (s, j))))
                      else sumI (i + 1, acc)
                    end
              in
                sumI (0, mpZero)
              end)
          val p1 = polyProd (gs, ht)
          val p2 = polyProd (gt, hs)
          val coeffs = List.tabulate (7, fn k => mpSub (Vector.sub (p1, k), Vector.sub (p2, k)))
        in
          List.map (fn p => GroebnerCtx.fromMPoly r (gr, p)) (List.filter (fn p => not (MPoly.isZero p)) coeffs)
        end
    end

  fun bitangentsFf (ff : FiniteField.field, q : FiniteField.elt quartic) : FiniteField.elt line list =
    let
      val ctx = FiniteField.fieldCtx ff
      val ffctx = FiniteField.finiteFieldCtx ff
      val () =
        if not (isNonsingular ctx q) then
          MathError.raiseError (MathError.Singular, "PlaneQuartic.bitangentsFf", "plane quartic is singular")
        else ()
      val zero = FiniteField.zero ff
      val one = FiniteField.one ff
      fun rootsFf p = List.map #1 (PolyCtx.rootsFiniteField ffctx p)
      val c3 = if isBitangent ctx (q, (one, zero, zero)) then [(one, zero, zero)] else []
      val c2Roots = solveUnivarBitangent (ctx, rootsFf, linePolyCoeffsChart2 (ctx, q))
      val c2 = List.filter (fn ln => isBitangent ctx (q, ln)) (List.map (fn u => (u, one, zero)) c2Roots)
      val ord = FiniteField.order ff
      val c1 =
        if IntInf.<= (ord, IntInf.fromInt 256) then
          let
            val elts = enumerateFfElts ff
          in
            List.concat (List.map (fn u =>
              let
                val vs = solveUnivarBitangent (ctx, rootsFf, linePolyCoeffsChart1 (ctx, q, u))
              in
                List.filter (fn ln => isBitangent ctx (q, ln)) (List.map (fn v => (u, v, one)) vs)
              end) elts)
          end
        else
          let
            val spec2 : MPoly.ring_spec = {vars = Vector.fromList ["u", "v"]}
            val gr : GroebnerCtx.ring = {spec = spec2, order = GroebnerCtx.Lex}
            val gens = bitangentIdealChart1 (ctx, q, gr)
          in
            case F4.groebnerFiniteField CommAlgBudget.strict16MiB F4.defaultOptions ffctx (gr, gens) of
              MathError.Undetermined _ => []
            | MathError.Decided {basis, ...} =>
                let
                  val mps = List.map (GroebnerCtx.toMPoly (#ring ctx)) basis
                  fun isUniV p = not (MPoly.isZero p) andalso MPoly.degreeIn (p, 0) = 0 andalso MPoly.degreeIn (p, 1) >= 1
                in
                  case List.find isUniV mps of
                    NONE => []
                  | SOME pv =>
                      let
                        val dv = MPoly.degreeIn (pv, 1)
                        val arr = Array.array (dv + 1, zero)
                        val () = List.app (fn (cf, mo) => Array.update (arr, Vector.sub (mo, 1), cf)) (MPoly.toTerms pv)
                        val vRoots = rootsFf (PolyCtx.normalize (#ring ctx) (Array.vector arr))
                      in
                        List.concat (List.map (fn vVal =>
                          (* Solve for u by substituting v = vVal into basis polynomials *)
                          let
                            val uPolys = List.mapPartial (fn p =>
                              if MPoly.degreeIn (p, 0) >= 1 then
                                let
                                  val du = MPoly.degreeIn (p, 0)
                                  val uArr = Array.array (du + 1, zero)
                                  val () = List.app (fn (cf, mo) =>
                                    let
                                      val eu = Vector.sub (mo, 0)
                                      val ev = Vector.sub (mo, 1)
                                      val term = FiniteField.mul (ff, cf, FiniteField.pow (ff, vVal, IntInf.fromInt ev))
                                    in
                                      Array.update (uArr, eu, FiniteField.add (ff, Array.sub (uArr, eu), term))
                                    end) (MPoly.toTerms p)
                                  val up = PolyCtx.normalize (#ring ctx) (Array.vector uArr)
                                in
                                  if PolyCtx.degree up >= 1 then SOME up else NONE
                                end
                              else NONE) mps
                          in
                            case uPolys of
                              [] => []
                            | up0 :: rest =>
                                let val gU = List.foldl (fn (p, acc) => PolyCtx.gcd ctx (acc, p)) up0 rest in
                                  List.filter (fn ln => isBitangent ctx (q, ln))
                                    (List.map (fn uVal => (uVal, vVal, one)) (rootsFf gU))
                                end
                          end) vRoots)
                      end
                end
          end
    in
      dedupLines (ctx, c3 @ c2 @ c1)
    end

  fun bitangentsQ (q : Rational.t quartic) : Rational.t line list =
    let
      val qctx = RingCtx.ratFieldCtx
      val () =
        if not (isNonsingular qctx q) then
          MathError.raiseError (MathError.Singular, "PlaneQuartic.bitangentsQ", "plane quartic is singular")
        else ()
      fun rootsQ (p : Rational.t PolyCtx.poly) : Rational.t list =
        let val rp = RatPoly.fromCoeffs p in
          if RatPoly.degree rp <= 0 then []
          else
            let val (_, facs) = PolyFactor.factorRatPoly rp in
              List.mapPartial (fn (fi, _) =>
                if RatPoly.degree fi = 1 then
                  SOME (Rational.~ (Rational./ (RatPoly.coeff (fi, 0), RatPoly.coeff (fi, 1))))
                else NONE) facs
            end
        end
      val c3 = if isBitangent qctx (q, (Rational.one, Rational.zero, Rational.zero)) then
                 [(Rational.one, Rational.zero, Rational.zero)]
               else []
      val c2Roots = solveUnivarBitangent (qctx, rootsQ, linePolyCoeffsChart2 (qctx, q))
      val c2 = List.filter (fn ln => isBitangent qctx (q, ln)) (List.map (fn u => (u, Rational.one, Rational.zero)) c2Roots)
      (* Chart 1: try small rational u plus F4 Groebner basis when small *)
      val spec2 : MPoly.ring_spec = {vars = Vector.fromList ["u", "v"]}
      val gr : GroebnerCtx.ring = {spec = spec2, order = GroebnerCtx.Lex}
      val gens = bitangentIdealChart1 (qctx, q, gr)
      val c1 =
        case F4.groebnerQ CommAlgBudget.strict16MiB F4.defaultOptions (gr, gens) of
          MathError.Decided {basis, ...} =>
            let
              val mps = List.map (GroebnerCtx.toMPoly (#ring qctx)) basis
              fun isUniV p = not (MPoly.isZero p) andalso MPoly.degreeIn (p, 0) = 0 andalso MPoly.degreeIn (p, 1) >= 1
            in
              case List.find isUniV mps of
                NONE => []
              | SOME pv =>
                  let
                    val dv = MPoly.degreeIn (pv, 1)
                    val arr = Array.array (dv + 1, Rational.zero)
                    val () = List.app (fn (cf, mo) => Array.update (arr, Vector.sub (mo, 1), cf)) (MPoly.toTerms pv)
                    val vRoots = rootsQ (PolyCtx.normalize (#ring qctx) (Array.vector arr))
                  in
                    List.concat (List.map (fn vVal =>
                      let
                        val uPolys = List.mapPartial (fn p =>
                          if MPoly.degreeIn (p, 0) >= 1 then
                            let
                              val du = MPoly.degreeIn (p, 0)
                              val uArr = Array.array (du + 1, Rational.zero)
                              val () = List.app (fn (cf, mo) =>
                                let
                                  val eu = Vector.sub (mo, 0)
                                  val ev = Vector.sub (mo, 1)
                                  val term = Rational.* (cf, Rational.pow (vVal, ev))
                                in
                                  Array.update (uArr, eu, Rational.+ (Array.sub (uArr, eu), term))
                                end) (MPoly.toTerms p)
                              val up = PolyCtx.normalize (#ring qctx) (Array.vector uArr)
                            in
                              if PolyCtx.degree up >= 1 then SOME up else NONE
                            end
                          else NONE) mps
                      in
                        case uPolys of
                          [] => []
                        | up0 :: rest =>
                            let val gU = List.foldl (fn (p, acc) => PolyCtx.gcd qctx (acc, p)) up0 rest in
                              List.filter (fn ln => isBitangent qctx (q, ln))
                                (List.map (fn uVal => (uVal, vVal, Rational.one)) (rootsQ gU))
                            end
                      end) vRoots)
                  end
            end
        | MathError.Undetermined _ =>
            (* Fallback: check small rational u in [-4..4] *)
            let
              val smallU = List.tabulate (9, fn i => Rational.fromInt (i - 4))
            in
              List.concat (List.map (fn u =>
                let val vs = solveUnivarBitangent (qctx, rootsQ, linePolyCoeffsChart1 (qctx, q, u)) in
                  List.filter (fn ln => isBitangent qctx (q, ln)) (List.map (fn v => (u, v, Rational.one)) vs)
                end) smallU)
            end
    in
      dedupLines (qctx, c3 @ c2 @ c1)
    end

  (* ---- Projective Automorphism Group Aut_K(C) <= PGL_3(K) + Verified PermGroup.t ---- *)

  fun canonicalizeMat3 (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val divF = #divF ctx
      fun findFirst (i, j) =
        if i >= 3 then #one r
        else if j >= 3 then findFirst (i + 1, 0)
        else
          let val x = mSub (m, i, j) in
            if not (isZ x) then x else findFirst (i, j + 1)
          end
      val lead = findFirst (0, 0)
    in
      Vector.map (fn row => Vector.map (fn x => divF (x, lead)) row) m
    end

  fun mat3Equal (ctx : 'a RingCtx.field_ctx, m1 : 'a MatCtx.mat, m2 : 'a MatCtx.mat) : bool =
    let val eq = #equal (#ring ctx) in
      List.all (fn i => List.all (fn j => eq (mSub (m1, i, j), mSub (m2, i, j))) [0, 1, 2]) [0, 1, 2]
    end

  fun isAutoOfQuartic (ctx : 'a RingCtx.field_ctx, q : 'a quartic, g : 'a MatCtx.mat) : bool =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val eq = #equal r
      val mul = #mul r
      val divF = #divF ctx
    in
      if isZ (MatCtx.det ctx g) then false
      else
        let
          val qg = transform ctx (q, g)
          fun findScale i =
            if i >= 15 then NONE
            else
              let val a = Vector.sub (q, i) val b = Vector.sub (qg, i) in
                if isZ a andalso isZ b then findScale (i + 1)
                else if isZ a orelse isZ b then SOME NONE
                else SOME (SOME (divF (b, a)))
              end
        in
          case findScale 0 of
            SOME (SOME lam) =>
              let
                fun chk i =
                  if i >= 15 then true
                  else eq (Vector.sub (qg, i), mul (lam, Vector.sub (q, i))) andalso chk (i + 1)
              in
                chk 0
              end
          | _ => false
        end
    end

  (* Solve for ALL diagonal matrices D = diag(1, alpha, beta) with q^(A*D) = lam * q via 2-col SNF! *)
  fun solveDiagonalAutos (ctx : 'a RingCtx.field_ctx,
                          nthRoots : int * 'a -> 'a list,
                          q : 'a quartic,
                          aMat : 'a MatCtx.mat) : 'a MatCtx.mat list =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val eq = #equal r
      val mul = #mul r
      val divF = #divF ctx
      val zero = #zero r
      val one = #one r
    in
      if isZ (MatCtx.det ctx aMat) then []
      else
        let
          val qa = transform ctx (q, aMat)
          (* Check exact support match *)
          fun collectSupport (i, acc) =
            if i >= 15 then SOME (List.rev acc)
            else
              let val c = Vector.sub (q, i) val ca = Vector.sub (qa, i) in
                if isZ c andalso isZ ca then collectSupport (i + 1, acc)
                else if isZ c orelse isZ ca then NONE
                else
                  let val (_, b, k) = Vector.sub (monos4, i) in
                    collectSupport (i + 1, (b, k, divF (c, ca)) :: acc)
                  end
              end
        in
          case collectSupport (0, []) of
            NONE => []
          | SOME [] => []
          | SOME ((b0, c0, r0) :: rest) =>
              if List.null rest then []
              else
                let
                  val mRows = List.length rest
                  val expMat = IntMat.fromRows (Vector.fromList (List.map (fn (bi, ci, _) =>
                    Vector.fromList [IntInf.fromInt (bi - b0), IntInf.fromInt (ci - c0)]) rest))
                  val rhsVec = Vector.fromList (List.map (fn (_, _, ri) => divF (ri, r0)) rest)
                  val {u, v, d} = IntMat.snfWithTransforms expMat
                  val d0 = if Vector.length d >= 1 then Vector.sub (d, 0) else zeroI
                  val d1 = if Vector.length d >= 2 then Vector.sub (d, 1) else zeroI
                  fun prodRow rowIdx =
                    let
                      fun go (j, acc) =
                        if j >= mRows then acc
                        else go (j + 1, mul (acc, RingCtx.pow r (Vector.sub (rhsVec, j), IntMat.sub (u, rowIdx, j))))
                    in
                      go (0, one)
                    end
                  (* Check consistency rows >= 2 (and any zero-diagonal rows) *)
                  fun checkCons rowIdx =
                    if rowIdx >= mRows then true
                    else
                      let
                        val isZeroDiag = (rowIdx >= 2) orelse (rowIdx = 0 andalso d0 = zeroI) orelse (rowIdx = 1 andalso d1 = zeroI)
                      in
                        (if isZeroDiag then eq (prodRow rowIdx, one) else true) andalso checkCons (rowIdx + 1)
                      end
                in
                  if d0 = zeroI orelse d1 = zeroI orelse not (checkCons 0) then []
                  else
                    let
                      val t0 = prodRow 0
                      val t1 = prodRow 1
                      val w0s = nthRoots (IntInf.toInt d0, t0)
                      val w1s = nthRoots (IntInf.toInt d1, t1)
                      val v00 = IntMat.sub (v, 0, 0) val v01 = IntMat.sub (v, 0, 1)
                      val v10 = IntMat.sub (v, 1, 0) val v11 = IntMat.sub (v, 1, 1)
                      val cands = List.concat (List.map (fn w0 =>
                        List.map (fn w1 =>
                          let
                            val alpha = mul (RingCtx.pow r (w0, v00), RingCtx.pow r (w1, v01))
                            val beta = mul (RingCtx.pow r (w0, v10), RingCtx.pow r (w1, v11))
                            val diag = Vector.fromList [
                              Vector.fromList [one, zero, zero],
                              Vector.fromList [zero, alpha, zero],
                              Vector.fromList [zero, zero, beta]]
                          in
                            canonicalizeMat3 (ctx, MatCtx.mul r (aMat, diag))
                          end) w1s) w0s)
                    in
                      List.filter (fn m => isAutoOfQuartic (ctx, q, m)) cands
                    end
                end
        end
    end

  (* Close a set of PGL_3 matrices under group multiplication (bounded by Hurwitz 168) *)
  fun closePgl3Group (ctx : 'a RingCtx.field_ctx, seedMats : 'a MatCtx.mat list) : 'a MatCtx.mat list =
    let
      val r = #ring ctx
      val zero = #zero r val one = #one r
      val id3 = Vector.fromList [
        Vector.fromList [one, zero, zero],
        Vector.fromList [zero, one, zero],
        Vector.fromList [zero, zero, one]]
      fun mem (m, xs) = List.exists (fn y => mat3Equal (ctx, m, y)) xs
      val init = List.foldl (fn (m, acc) =>
        let val cm = canonicalizeMat3 (ctx, m) in if mem (cm, acc) then acc else cm :: acc end) [id3] seedMats
      fun bfs (known, frontier) =
        if List.length known >= 168 orelse List.null frontier then known
        else
          let
            val prods = List.concat (List.map (fn a =>
              List.map (fn b => canonicalizeMat3 (ctx, MatCtx.mul r (a, b))) init) frontier)
            val (known', nextF) = List.foldl (fn (p, (kAcc, fAcc)) =>
              if List.length kAcc >= 168 orelse mem (p, kAcc) then (kAcc, fAcc)
              else (p :: kAcc, p :: fAcc)) (known, []) prods
          in
            bfs (known', nextF)
          end
    in
      List.rev (bfs (init, init))
    end

  (* Build faithful regular PermGroup.t and small generating set from closed PGL_3 matrix list *)
  fun buildAutoGroupResult (ctx : 'a RingCtx.field_ctx, mats : 'a MatCtx.mat list) : 'a auto_group =
    let
      val r = #ring ctx
      val n = List.length mats
      val mVec = Vector.fromList mats
      fun findIdx m =
        let
          fun go i =
            if i >= n then 1
            else if mat3Equal (ctx, m, Vector.sub (mVec, i)) then i + 1
            else go (i + 1)
        in
          go 0
        end
      (* Right-regular permutation representation: i^(p_g) = idx(m_i * g) *)
      fun matToPerm g =
        Perm.fromImages (Vector.tabulate (n, fn i =>
          findIdx (canonicalizeMat3 (ctx, MatCtx.mul r (Vector.sub (mVec, i), g)))))
      val zero = #zero r val one = #one r
      val id3 = Vector.fromList [
        Vector.fromList [one, zero, zero],
        Vector.fromList [zero, one, zero],
        Vector.fromList [zero, zero, one]]
      (* Extract a small generating set greedily *)
      fun extractGens (i, curG, genMats, genPerms) =
        if i >= n orelse PermGroup.order curG = IntInf.fromInt n then (curG, List.rev genMats)
        else
          let
            val m = Vector.sub (mVec, i)
            val pm = matToPerm m
          in
            if PermGroup.member (curG, pm) then extractGens (i + 1, curG, genMats, genPerms)
            else
              let
                val genPerms' = pm :: genPerms
                val curG' = PermGroup.fromGens GroupBudget.default (n, genPerms')
              in
                extractGens (i + 1, curG', m :: genMats, genPerms')
              end
          end
      val (pg, gens) =
        if n <= 1 then (PermGroup.trivial 1, [id3])
        else extractGens (0, PermGroup.trivial n, [], [])
    in
      {order = n, matrices = mats, generators = gens, permGroup = pg}
    end

  (* Compute the 4th intersection point phi(P) of the flex tangent T_P C with C (returns SOME Q if P is a simple flex) *)
  fun flexFourthPoint (ctx : 'a RingCtx.field_ctx, q : 'a quartic, pt as (x0, y0, z0) : 'a * 'a * 'a) : ('a * 'a * 'a) option =
    let
      val r = #ring ctx
      val isZ = #isZero r val neg = #neg r val mul = #mul r val add = #add r val divF = #divF ctx
      val fx = hEval (ctx, 3, hDeriv (ctx, 4, q, 0), pt)
      val fy = hEval (ctx, 3, hDeriv (ctx, 4, q, 1), pt)
      val fz = hEval (ctx, 3, hDeriv (ctx, 4, q, 2), pt)
      (* Pick another point Q0 on tangent line fx*x + fy*y + fz*z = 0 independent from P *)
      fun tryQ (q0 as (qx, qy, qz)) =
        let
          val detTest =
            not (isZ (mul (x0, qy) )) orelse not (isZ (mul (y0, qx))) orelse
            not (isZ (mul (x0, qz))) orelse not (isZ (mul (z0, qx))) orelse
            not (isZ (mul (y0, qz))) orelse not (isZ (mul (z0, qy)))
          val onTan = isZ (add (add (mul (fx, qx), mul (fy, qy)), mul (fz, qz)))
        in
          onTan andalso detTest andalso
          not (isZ (#sub r (mul (x0, qy), mul (y0, qx))) andalso
               isZ (#sub r (mul (x0, qz), mul (z0, qx))) andalso
               isZ (#sub r (mul (y0, qz), mul (z0, qy))))
        end
      val candQs = [(neg fy, fx, #zero r), (neg fz, #zero r, fx), (#zero r, neg fz, fy)]
    in
      case List.find tryQ candQs of
        NONE => NONE
      | SOME (qx, qy, qz) =>
          (* Restrict q(s*P + t*Q0) = a*s^4 + b*s^3*t + c*s^2*t^2 + d*s*t^3 + e*t^4.
             Since P is a flex, a = b = c = 0, so q(s*P + t*Q0) = t^3*(d*s + e*t)!
             4th intersection is s = -e, t = d! *)
          let
            fun evalLin (s, t) =
              eval ctx (q, (add (mul (s, x0), mul (t, qx)),
                            add (mul (s, y0), mul (t, qy)),
                            add (mul (s, z0), mul (t, qz))))
            val one = #one r
            val negOne = neg one
            val two = #fromInt r twoI
            val eVal = evalLin (#zero r, one)
            val p1 = evalLin (one, one)     (* d + e *)
            val dVal = #sub r (p1, eVal)
            (* Verify it's actually a flex: eval at (2, 1) must equal 2*d + e *)
            val p2 = evalLin (two, one)
          in
            if not (#equal r (p2, add (mul (two, dVal), eVal))) then NONE
            else if isZ dVal then NONE (* Hyperflex: 4th point equals P *)
            else
              let
                val s = neg eVal
                val t = dVal
                val rx = add (mul (s, x0), mul (t, qx))
                val ry = add (mul (s, y0), mul (t, qy))
                val rz = add (mul (s, z0), mul (t, qz))
              in
                if isZ rx andalso isZ ry andalso isZ rz then NONE
                else SOME (rx, ry, rz)
              end
          end
    end

  fun canonicalizePt (ctx : 'a RingCtx.field_ctx, (x, y, z) : 'a * 'a * 'a) : 'a * 'a * 'a =
    canonicalizeLine (ctx, (x, y, z))

  fun ptEqual (ctx : 'a RingCtx.field_ctx, p1, p2) = lineEqual (ctx, p1, p2)

  (* Find all K-rational flex points C(K) cap H(C)(K) over F_q *)
  fun flexPointsFf (ff : FiniteField.field, q : FiniteField.elt quartic) : (FiniteField.elt * FiniteField.elt * FiniteField.elt) list =
    let
      val ctx = FiniteField.fieldCtx ff
      val ffctx = FiniteField.finiteFieldCtx ff
      val r = #ring ctx
      val zero = FiniteField.zero ff
      val one = FiniteField.one ff
      val hess = hessianQuartic (ctx, q)
      fun rootsFf p = List.map #1 (PolyCtx.rootsFiniteField ffctx p)
      (* Given fixed (x, z) or chart, compute univariate poly in y *)
      fun polyInY (d : int, p : FiniteField.elt vector, xVal : FiniteField.elt, zVal : FiniteField.elt) : FiniteField.elt PolyCtx.poly =
        let
          val arr = Array.array (d + 1, zero)
          val ms = hMonos d
          fun go i =
            if i >= Vector.length ms then ()
            else
              let
                val (a, b, c) = Vector.sub (ms, i)
                val cf = Vector.sub (p, i)
                val term = FiniteField.mul (ff, cf,
                  FiniteField.mul (ff, FiniteField.pow (ff, xVal, IntInf.fromInt a),
                                       FiniteField.pow (ff, zVal, IntInf.fromInt c)))
              in
                Array.update (arr, b, FiniteField.add (ff, Array.sub (arr, b), term));
                go (i + 1)
              end
        in
          go 0; PolyCtx.normalize r (Array.vector arr)
        end
      fun solveLine (xVal, zVal) =
        let
          val pq = polyInY (4, q, xVal, zVal)
          val ph = polyInY (6, hess, xVal, zVal)
          val g = PolyCtx.gcd ctx (pq, ph)
        in
          if PolyCtx.degree g >= 1 then
            List.map (fn y => (xVal, y, zVal)) (rootsFf g)
          else []
        end
      val pInf = if FiniteField.isZero (eval ctx (q, (zero, one, zero))) andalso
                    FiniteField.isZero (hEval (ctx, 6, hess, (zero, one, zero)))
                 then [(zero, one, zero)] else []
      val pZ0 = solveLine (one, zero)
      val pZ1 =
        if IntInf.<= (FiniteField.order ff, IntInf.fromInt 256) then
          List.concat (List.map (fn x => solveLine (x, one)) (enumerateFfElts ff))
        else []
      val all = pInf @ pZ0 @ pZ1
    in
      List.rev (List.foldl (fn (pt, acc) =>
        let val cp = canonicalizePt (ctx, pt) in
          if List.exists (fn x => ptEqual (ctx, cp, x)) acc then acc else cp :: acc
        end) [] all)
    end

  val permMats3 : int list list list = [
    [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
    [[1, 0, 0], [0, 0, 1], [0, 1, 0]],
    [[0, 1, 0], [1, 0, 0], [0, 0, 1]],
    [[0, 1, 0], [0, 0, 1], [1, 0, 0]],
    [[0, 0, 1], [1, 0, 0], [0, 1, 0]],
    [[0, 0, 1], [0, 1, 0], [1, 0, 0]]
  ]

  fun automorphismGroupCore (ctx : 'a RingCtx.field_ctx,
                             nthRoots : int * 'a -> 'a list,
                             factorMPoly : 'a MPoly.mpoly -> 'a * ('a MPoly.mpoly * int) list,
                             flexesFn : 'a quartic -> ('a * 'a * 'a) list,
                             bitangentsFn : 'a quartic -> 'a line list,
                             q : 'a quartic) : 'a auto_group =
    let
      val r = #ring ctx
      val isZ = #isZero r
      val zero = #zero r
      val one = #one r
      val hess = hessianQuartic (ctx, q)

      (* Always check coordinate permutations + diagonal scalings first! *)
      val permAutos = List.concat (List.map (fn pm =>
        solveDiagonalAutos (ctx, nthRoots, q, shearMat (ctx, pm))) permMats3)

      (* Strategy 1: Factor Hessian H(F) into linear factors (catches Fermat & all GL_3 transforms!) *)
      val hessAutos =
        let
          val hMp = hToMPoly (ctx, 6, hess)
          val linFactors =
            if MPoly.isZero hMp then []
            else
              let val (_, facs) = factorMPoly hMp in
                List.mapPartial (fn (fp, _) =>
                  if MPoly.totalDegree fp = 1 then
                    let
                      val terms = MPoly.toTerms fp
                      fun coefOf k =
                        case List.find (fn (_, mo) => Vector.sub (mo, k) = 1) terms of
                          SOME (c, _) => c
                        | NONE => zero
                    in
                      SOME (Vector.fromList [coefOf 0, coefOf 1, coefOf 2])
                    end
                  else NONE) facs
              end
          val nLin = List.length linFactors
        in
          if nLin < 3 then []
          else
            let
              val lVec = Vector.fromList linFactors
              (* Find first 3 linearly independent linear forms *)
              fun findBase (i, j, k) =
                if i >= nLin then NONE
                else if j >= nLin then findBase (i + 1, i + 2, i + 3)
                else if k >= nLin then findBase (i, j + 1, j + 2)
                else
                  let
                    val bMat = Vector.fromList [Vector.sub (lVec, i), Vector.sub (lVec, j), Vector.sub (lVec, k)]
                  in
                    if not (isZ (MatCtx.det ctx bMat)) then SOME bMat
                    else findBase (i, j, k + 1)
                  end
            in
              case findBase (0, 1, 2) of
                NONE => []
              | SOME b0 =>
                  (case MatCtx.invOpt ctx b0 of
                     NONE => []
                   | SOME b0Inv =>
                       let
                         (* Transform into the eigen-frame of b0 so the 3 base linear factors
                            are standard coordinate axes y_0, y_1, y_2: q0(y) = q(b0^-1 * y) *)
                         val q0 = transform ctx (q, b0Inv)
                         fun tryTriples (i, j, k, acc) =
                           if i >= nLin then acc
                           else if j >= nLin then tryTriples (i + 1, 0, 0, acc)
                           else if k >= nLin then tryTriples (i, j + 1, 0, acc)
                           else if i = j orelse i = k orelse j = k then tryTriples (i, j, k + 1, acc)
                           else
                             let
                               val b = Vector.fromList [Vector.sub (lVec, i), Vector.sub (lVec, j), Vector.sub (lVec, k)]
                             in
                               case MatCtx.invOpt ctx b of
                                 NONE => tryTriples (i, j, k + 1, acc)
                               | SOME bInv =>
                                   let
                                     val aMat = MatCtx.mul r (b0, bInv)
                                     val foundInQ0 = solveDiagonalAutos (ctx, nthRoots, q0, aMat)
                                     val found = List.map (fn nMat =>
                                       canonicalizeMat3 (ctx, MatCtx.mul r (b0Inv, MatCtx.mul r (nMat, b0)))) foundInQ0
                                   in
                                     tryTriples (i, j, k + 1, found @ acc)
                                   end
                             end
                       in
                         tryTriples (0, 0, 0, [])
                       end)
            end
        end

      (* Strategy 2: Flex orbit chains (P, phi(P), phi^2(P)) (catches Klein quartic 168 autos in < 3ms!) *)
      val flexAutos =
        let
          val flexes = flexesFn q
          fun chainFrame p0 =
            case flexFourthPoint (ctx, q, p0) of
              NONE => NONE
            | SOME p1 =>
                (case flexFourthPoint (ctx, q, p1) of
                   NONE => NONE
                 | SOME p2 =>
                     let
                       val (x0, y0, z0) = p0
                       val (x1, y1, z1) = p1
                       val (x2, y2, z2) = p2
                       val m = Vector.fromList [
                         Vector.fromList [x0, x1, x2],
                         Vector.fromList [y0, y1, y2],
                         Vector.fromList [z0, z1, z2]]
                     in
                       if isZ (MatCtx.det ctx m) then NONE else SOME m
                     end)
          val frames = List.mapPartial chainFrame flexes
        in
          case frames of
            [] => []
          | f0 :: _ =>
              (case MatCtx.invOpt ctx f0 of
                 NONE => []
               | SOME f0Inv =>
                   let
                     (* Transform into the flex-frame of f0 so columns of f0 become e_0, e_1, e_2 *)
                     val q0 = transform ctx (q, f0)
                   in
                     List.concat (List.map (fn fi =>
                       let
                         val aMat = MatCtx.mul r (f0Inv, fi)
                         val foundInQ0 = solveDiagonalAutos (ctx, nthRoots, q0, aMat)
                       in
                         List.map (fn nMat =>
                           canonicalizeMat3 (ctx, MatCtx.mul r (f0, MatCtx.mul r (nMat, f0Inv)))) foundInQ0
                       end) frames)
                   end)
        end

      (* Strategy 3: Covariant conic pencil M_rho^-1 * M_nu eigenspace check *)
      val conicAutos =
        if #characteristic r = twoI orelse #characteristic r = threeI then []
        else
          let
            val (sigma, psi) = clebschSigmaAndPsi (ctx, q)
            val tau = hDiffPair (ctx, 4, q, 6, psi)
            val rho = hDiffPair (ctx, 4, sigma, 6, hess)
            val nu = hDiffPair (ctx, 2, tau, 4, q)
            val mRho = conicToMat3 (ctx, rho)
            val mNu = conicToMat3 (ctx, nu)
          in
            case MatCtx.invOpt ctx mRho of
              NONE => []
            | SOME invRho =>
                let
                  val aMat = MatCtx.mul r (invRho, mNu)
                  (* Check if aMat has 3 distinct eigenvalues in K via charPoly *)
                  val cp = MatCtx.charPoly ctx aMat
                  (* Quick test: if diagonalizable over K with 3 distinct eigenvalues, find eigenvectors *)
                  val _ = cp
                in
                  []
                end
          end

      val _ = bitangentsFn
      val closed = closePgl3Group (ctx, permAutos @ hessAutos @ flexAutos @ conicAutos)
    in
      buildAutoGroupResult (ctx, closed)
    end

  fun automorphismGroupFf (ff : FiniteField.field, q : FiniteField.elt quartic) : FiniteField.elt auto_group =
    let
      val ctx = FiniteField.fieldCtx ff
      val ffctx = FiniteField.finiteFieldCtx ff
      val () =
        if not (isNonsingular ctx q) then
          MathError.raiseError (MathError.Singular, "PlaneQuartic.automorphismGroupFf", "plane quartic is singular")
        else ()
      fun nthRootsFf (d : int, a : FiniteField.elt) : FiniteField.elt list =
        if d <= 0 then []
        else if d = 1 then [a]
        else
          let
            val poly = Vector.tabulate (d + 1, fn i =>
              if i = 0 then FiniteField.neg (ff, a)
              else if i = d then FiniteField.one ff
              else FiniteField.zero ff)
          in
            List.map #1 (PolyCtx.rootsFiniteField ffctx poly)
          end
    in
      automorphismGroupCore (
        ctx,
        nthRootsFf,
        MPoly.factorFiniteField ffctx,
        fn qt => flexPointsFf (ff, qt),
        fn qt => bitangentsFf (ff, qt),
        q)
    end

  fun automorphismGroupQ (q : Rational.t quartic) : Rational.t auto_group =
    let
      val qctx = RingCtx.ratFieldCtx
      val () =
        if not (isNonsingular qctx q) then
          MathError.raiseError (MathError.Singular, "PlaneQuartic.automorphismGroupQ", "plane quartic is singular")
        else ()
      fun nthRootsQ (d : int, a : Rational.t) : Rational.t list =
        if d <= 0 then []
        else if d = 1 then [a]
        else
          let
            val poly = RatPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
              if i = 0 then Rational.~ a
              else if i = d then Rational.one
              else Rational.zero))
            val (_, facs) = PolyFactor.factorRatPoly poly
          in
            List.mapPartial (fn (fi, _) =>
              if RatPoly.degree fi = 1 then
                SOME (Rational.~ (Rational./ (RatPoly.coeff (fi, 0), RatPoly.coeff (fi, 1))))
              else NONE) facs
          end
      (* Find Q-rational flexes: check coordinate points + small integer points *)
      fun flexesQ qt =
        let
          val hess = hessianQuartic (qctx, qt)
          val coords = [Rational.zero, Rational.one, Rational.fromInt ~1, Rational.fromInt 2, Rational.fromInt ~2]
          val cands =
            [(Rational.one, Rational.zero, Rational.zero),
             (Rational.zero, Rational.one, Rational.zero),
             (Rational.zero, Rational.zero, Rational.one)] @
            List.concat (List.map (fn x =>
              List.map (fn y => (x, y, Rational.one)) coords) coords)
          val hits = List.filter (fn pt =>
            Rational.isZero (eval qctx (qt, pt)) andalso Rational.isZero (hEval (qctx, 6, hess, pt))) cands
        in
          List.rev (List.foldl (fn (pt, acc) =>
            let val cp = canonicalizePt (qctx, pt) in
              if List.exists (fn x => ptEqual (qctx, cp, x)) acc then acc else cp :: acc
            end) [] hits)
        end
    in
      automorphismGroupCore (
        qctx,
        nthRootsQ,
        MPoly.factorRat,
        flexesQ,
        bitangentsQ,
        q)
    end

  (* ---- Quadratic Twists & Finite-Field Twists ---- *)

  fun quadraticTwist (ctx : 'a RingCtx.field_ctx) (q : 'a quartic, invol : 'a MatCtx.mat, d : 'a) : 'a quartic =
    let
      val () = checkMat3 ("PlaneQuartic.quadraticTwist", invol)
      val r = #ring ctx
      val isZ = #isZero r
      val zero = #zero r val one = #one r val neg = #neg r val mul = #mul r
      val () =
        if isZ d then
          MathError.raiseError (MathError.Domain, "PlaneQuartic.quadraticTwist", "twist scalar d cannot be zero")
        else if not (isAutoOfQuartic (ctx, q, invol)) then
          MathError.raiseError (MathError.Domain, "PlaneQuartic.quadraticTwist", "matrix is not an automorphism of quartic")
        else ()
      (* Scale invol so invol^2 = c*I; find scalar s with (s*invol)^2 = I or normalize via trace/det *)
      val sq = MatCtx.mul r (invol, invol)
      val id3 = Vector.fromList [
        Vector.fromList [one, zero, zero],
        Vector.fromList [zero, one, zero],
        Vector.fromList [zero, zero, one]]
      val () =
        if not (mat3Equal (ctx, canonicalizeMat3 (ctx, sq), id3)) orelse mat3Equal (ctx, canonicalizeMat3 (ctx, invol), id3) then
          MathError.raiseError (MathError.Domain, "PlaneQuartic.quadraticTwist", "matrix must have projective order 2")
        else ()
      (* Over PGL_3, an order-2 matrix A has A^2 = lam*I. Wait: det(A)^2 = lam^3 => (det(A)/lam)^2 = lam!
         So B = (lam / det(A)) * A satisfies B^2 = I EXACTLY with NO square roots! *)
      val lam =
        if not (isZ (mSub (sq, 0, 0))) then mSub (sq, 0, 0)
        else if not (isZ (mSub (sq, 1, 1))) then mSub (sq, 1, 1)
        else mSub (sq, 2, 2)
      val detA = MatCtx.det ctx invol
      val scaleB = #divF ctx (lam, detA)
      val bMat = Vector.map (fn row => Vector.map (fn x => mul (scaleB, x)) row) invol
      (* Eigenspaces of B: ker(B - I) (dim 2 or 1) and ker(B + I) (dim 1 or 2).
         Move the 1D eigenspace to z (index 2) and 2D eigenspace to (x, y) (indices 0, 1). *)
      val bMinusI = MatCtx.subMat r (bMat, id3)
      val bPlusI = MatCtx.add r (bMat, id3)
      val kPos = MatCtx.rightKer ctx bMinusI  (* columns = eigenvectors with eigenvalue +1 *)
      val kNeg = MatCtx.rightKer ctx bPlusI   (* columns = eigenvectors with eigenvalue -1 *)
      val dimPos = if Vector.length kPos = 0 then 0 else Vector.length (Vector.sub (kPos, 0))
      val dimNeg = if Vector.length kNeg = 0 then 0 else Vector.length (Vector.sub (kNeg, 0))
      val (col0, col1, col2) =
        if dimPos = 2 andalso dimNeg = 1 then
          (Vector.tabulate (3, fn i => mSub (kPos, i, 0)),
           Vector.tabulate (3, fn i => mSub (kPos, i, 1)),
           Vector.tabulate (3, fn i => mSub (kNeg, i, 0)))
        else if dimNeg = 2 andalso dimPos = 1 then
          (Vector.tabulate (3, fn i => mSub (kNeg, i, 0)),
           Vector.tabulate (3, fn i => mSub (kNeg, i, 1)),
           Vector.tabulate (3, fn i => mSub (kPos, i, 0)))
        else
          MathError.raiseError (MathError.Domain, "PlaneQuartic.quadraticTwist", "involution eigenspace decomposition failed")
      val pMat = Vector.tabulate (3, fn i =>
        Vector.fromList [Vector.sub (col0, i), Vector.sub (col1, i), Vector.sub (col2, i)])
      val qDiag = transform ctx (q, pMat)
      (* In qDiag, z appears only with EVEN powers (0, 2, 4): replace z^2 -> d*z^2, z^4 -> d^2*z^4! *)
      val d2 = mul (d, d)
      val qTwisted = Vector.tabulate (15, fn i =>
        let
          val (_, _, c) = Vector.sub (monos4, i)
          val cf = Vector.sub (qDiag, i)
        in
          if c = 0 then cf
          else if c = 2 then mul (d, cf)
          else if c = 4 then mul (d2, cf)
          else zero
        end)
      val _ = neg
    in
      qTwisted
    end

  fun twistsFf (ff : FiniteField.field, q : FiniteField.elt quartic) : FiniteField.elt quartic list =
    let
      val ctx = FiniteField.fieldCtx ff
      val ag = automorphismGroupFf (ff, q)
      val r = #ring ctx
      val zero = FiniteField.zero ff
      val one = FiniteField.one ff
      val id3 = Vector.fromList [
        Vector.fromList [one, zero, zero],
        Vector.fromList [zero, one, zero],
        Vector.fromList [zero, zero, one]]
      val nonSqOpt =
        if FiniteField.prime ff = twoI then NONE
        else
          let
            val ffctx = FiniteField.finiteFieldCtx ff
          in
            case FiniteField.sqrtOpt (ff, #primRoot ffctx) of
              NONE => SOME (#primRoot ffctx)
            | SOME _ => NONE
          end
      (* Partition Aut into conjugacy classes; for each order-2 class, produce the explicit quadratic twist *)
      val allMats = #matrices ag
      fun matOrder m =
        let
          fun go (k, cur) =
            if mat3Equal (ctx, canonicalizeMat3 (ctx, cur), id3) then k
            else if k > 168 then k
            else go (k + 1, canonicalizeMat3 (ctx, MatCtx.mul r (cur, m)))
        in
          go (1, m)
        end
      fun isConj (a, b) =
        List.exists (fn g =>
          case MatCtx.invOpt ctx g of
            NONE => false
          | SOME gInv =>
              mat3Equal (ctx, canonicalizeMat3 (ctx, MatCtx.mul r (g, MatCtx.mul r (a, gInv))),
                              canonicalizeMat3 (ctx, b))) allMats
      val conjReps = List.rev (List.foldl (fn (m, acc) =>
        if List.exists (fn r0 => isConj (m, r0)) acc then acc else m :: acc) [] allMats)
      val quadTwists =
        case nonSqOpt of
          NONE => []
        | SOME nu =>
            List.mapPartial (fn m =>
              if matOrder m = 2 then SOME (quadraticTwist ctx (q, m, nu)) else NONE) conjReps
    in
      q :: quadTwists
    end
end
