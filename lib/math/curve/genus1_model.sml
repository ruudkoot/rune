(* Tom Fisher's models of genus one curves of degrees n = 2, 3, 4, 5:
   invariants, Hessians, Jacobians, n-covering maps, Cremona-Fisher-Stoll
   minimization, and Cremona-Stoll SL_n(Z) LLL reduction.

   Implements: GENUS1_MODEL *)

structure Genus1Model :> GENUS1_MODEL =
struct
  type 'a deg2 = {a : 'a, b : 'a, c : 'a, d : 'a, e : 'a}

  type 'a deg3 = {
    a : 'a, b : 'a, c : 'a,
    a2 : 'a, a3 : 'a, b1 : 'a, b3 : 'a, c1 : 'a, c2 : 'a, m : 'a
  }

  type 'a deg4 = {m1 : 'a MatCtx.mat, m2 : 'a MatCtx.mat}

  type 'a deg5 = {mats : 'a MatCtx.mat vector}

  datatype 'a model =
      Deg2 of 'a deg2
    | Deg3 of 'a deg3
    | Deg4 of 'a deg4
    | Deg5 of 'a deg5

  type 'a invariants = {c4 : 'a, c6 : 'a, disc : 'a, j : 'a}

  type 'a transform = {
    u : 'a MatCtx.mat,
    g : 'a MatCtx.mat option,
    scale : 'a
  }

  type red_result = {
    model : Rational.t model,
    transform : Rational.t transform,
    invariants : Rational.t invariants
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Small field and matrix helpers ---- *)

  fun checkCharNot23 (oper : string, ctx : 'a RingCtx.field_ctx) : unit =
    let val ch = #characteristic (#ring ctx) in
      if ch = twoI orelse ch = threeI then
        MathError.raiseError (MathError.Unsupported, oper, "characteristic 2 and 3 are not supported")
      else ()
    end

  fun mSub (m : 'a MatCtx.mat, i : int, j : int) : 'a =
    Vector.sub (Vector.sub (m, i), j)

  fun idMat (ctx : 'a RingCtx.field_ctx, n : int) : 'a MatCtx.mat =
    let val r = #ring ctx in
      Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => if i = j then #one r else #zero r))
    end

  fun scaleMat (ctx : 'a RingCtx.field_ctx, s : 'a, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    let val mul = #mul (#ring ctx) in
      Vector.map (fn row => Vector.map (fn x => mul (s, x)) row) m
    end

  fun matVec (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat, v : 'a vector) : 'a vector =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val n = Vector.length m
      val k = Vector.length v
    in
      Vector.tabulate (n, fn i =>
        let
          val row = Vector.sub (m, i)
          fun go (j, acc) =
            if j >= k then acc
            else go (j + 1, add (acc, mul (Vector.sub (row, j), Vector.sub (v, j))))
        in
          go (0, #zero r)
        end)
    end

  fun quadEval (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat, v : 'a vector) : 'a =
    let
      val r = #ring ctx
      val mv = matVec (ctx, m, v)
      val n = Vector.length v
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, #add r (acc, #mul r (Vector.sub (v, i), Vector.sub (mv, i))))
    in
      go (0, #zero r)
    end

  fun det3 (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val a00 = mSub (m, 0, 0) val a01 = mSub (m, 0, 1) val a02 = mSub (m, 0, 2)
      val a10 = mSub (m, 1, 0) val a11 = mSub (m, 1, 1) val a12 = mSub (m, 1, 2)
      val a20 = mSub (m, 2, 0) val a21 = mSub (m, 2, 1) val a22 = mSub (m, 2, 2)
      val m0 = mul (a00, sub (mul (a11, a22), mul (a12, a21)))
      val m1 = mul (a01, sub (mul (a10, a22), mul (a12, a20)))
      val m2 = mul (a02, sub (mul (a10, a21), mul (a11, a20)))
    in
      add (sub (m0, m1), m2)
    end

  fun det4 (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      fun minor3 col =
        Vector.tabulate (3, fn i =>
          Vector.tabulate (3, fn j =>
            mSub (m, i + 1, if j < col then j else j + 1)))
      val t0 = mul (mSub (m, 0, 0), det3 (ctx, minor3 0))
      val t1 = mul (mSub (m, 0, 1), det3 (ctx, minor3 1))
      val t2 = mul (mSub (m, 0, 2), det3 (ctx, minor3 2))
      val t3 = mul (mSub (m, 0, 3), det3 (ctx, minor3 3))
    in
      sub (add (sub (t0, t1), t2), t3)
    end

  fun adj4 (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val neg = #neg r
      fun cofactor (row, col) =
        let
          val subM = Vector.tabulate (3, fn i =>
            Vector.tabulate (3, fn j =>
              mSub (m, if i < row then i else i + 1, if j < col then j else j + 1)))
          val d = det3 (ctx, subM)
        in
          if (row + col) mod 2 = 0 then d else neg d
        end
    in
      Vector.tabulate (4, fn i => Vector.tabulate (4, fn j => cofactor (j, i)))
    end

  fun checkSymMat (oper : string, ctx : 'a RingCtx.field_ctx, n : int, m : 'a MatCtx.mat) : unit =
    let
      val eq = #equal (#ring ctx)
      val () =
        if Vector.length m <> n orelse Vector.exists (fn r => Vector.length r <> n) m then
          MathError.raiseError (MathError.DimensionMismatch, oper, "expected " ^ Int.toString n ^ "x" ^ Int.toString n ^ " matrix")
        else ()
      fun chk (i, j) =
        if i >= n then ()
        else if j >= n then chk (i + 1, i + 2)
        else if not (eq (mSub (m, i, j), mSub (m, j, i))) then
          MathError.raiseError (MathError.Domain, oper, "matrix must be symmetric")
        else chk (i, j + 1)
    in
      chk (0, 1)
    end

  fun checkSkewMat (oper : string, ctx : 'a RingCtx.field_ctx, n : int, m : 'a MatCtx.mat) : unit =
    let
      val r = #ring ctx
      val eq = #equal r
      val neg = #neg r
      val () =
        if Vector.length m <> n orelse Vector.exists (fn row => Vector.length row <> n) m then
          MathError.raiseError (MathError.DimensionMismatch, oper, "expected " ^ Int.toString n ^ "x" ^ Int.toString n ^ " matrix")
        else ()
      fun chk (i, j) =
        if i >= n then ()
        else if j >= n then chk (i + 1, i)
        else if i = j then
          if not (#isZero r (mSub (m, i, i))) then
            MathError.raiseError (MathError.Domain, oper, "skew-symmetric matrix must have zero diagonal")
          else chk (i, j + 1)
        else if not (eq (mSub (m, i, j), neg (mSub (m, j, i)))) then
          MathError.raiseError (MathError.Domain, oper, "matrix must be skew-symmetric")
        else chk (i, j + 1)
    in
      chk (0, 0)
    end

  (* ---- Constructors & Inspection ---- *)

  fun degree (m : 'a model) : int =
    case m of
      Deg2 _ => 2
    | Deg3 _ => 3
    | Deg4 _ => 4
    | Deg5 _ => 5

  fun makeDeg2 (a, b, c, d, e) = Deg2 {a = a, b = b, c = c, d = d, e = e}
  fun makeDeg3 d3 = Deg3 d3

  fun makeDeg4 (ctx : 'a RingCtx.field_ctx) (m1, m2) =
    (checkSymMat ("Genus1Model.makeDeg4", ctx, 4, m1);
     checkSymMat ("Genus1Model.makeDeg4", ctx, 4, m2);
     Deg4 {m1 = m1, m2 = m2})

  fun makeDeg5 (ctx : 'a RingCtx.field_ctx) (mats : 'a MatCtx.mat vector) =
    let
      val () =
        if Vector.length mats <> 5 then
          MathError.raiseError (MathError.DimensionMismatch, "Genus1Model.makeDeg5", "expected 5 skew-symmetric 5x5 matrices")
        else ()
      val () = Vector.app (fn m => checkSkewMat ("Genus1Model.makeDeg5", ctx, 5, m)) mats
    in
      Deg5 {mats = mats}
    end

  (* Convert any Weierstrass model to short Weierstrass y^2 = x^3 + A*x + B (char <> 2, 3) *)
  fun toShortAB (ctx : 'a RingCtx.field_ctx, w : 'a Ell.weierstrass) : 'a * 'a =
    let
      val invs = Ell.invariantsCtx ctx w
      val r = #ring ctx
      val divF = #divF ctx
      val neg = #neg r
      val c48 = #fromInt r (IntInf.fromInt 48)
      val c864 = #fromInt r (IntInf.fromInt 864)
      (* y^2 = x^3 + A*x + B has c4 = -48*A, c6 = -864*B *)
      val aShort = neg (divF (#c4 invs, c48))
      val bShort = neg (divF (#c6 invs, c864))
    in
      (aShort, bShort)
    end

  fun fromEllipticCurve (ctx : 'a RingCtx.field_ctx) (n : int, w : 'a Ell.weierstrass) : 'a model =
    let
      val () = checkCharNot23 ("Genus1Model.fromEllipticCurve", ctx)
      val r = #ring ctx
      val z = #zero r
      val one = #one r
      val neg = #neg r
      val half = #inv ctx (#fromInt r twoI)
      val negHalf = neg half
      val (aS, bS) = toShortAB (ctx, w)
    in
      case n of
        2 => Deg2 {a = z, b = one, c = z, d = aS, e = bS}
      | 3 => Deg3 {a = one, b = z, c = bS, a2 = z, a3 = z, b1 = z, b3 = neg one, c1 = aS, c2 = z, m = z}
      | 4 =>
          let
            val m1 = Vector.fromList [
              Vector.fromList [z, z, z, half],
              Vector.fromList [z, neg one, z, z],
              Vector.fromList [z, z, z, z],
              Vector.fromList [half, z, z, z]]
            val m2 = Vector.fromList [
              Vector.fromList [neg bS, #mul r (negHalf, aS), z, z],
              Vector.fromList [#mul r (negHalf, aS), z, z, negHalf],
              Vector.fromList [z, z, one, z],
              Vector.fromList [z, negHalf, z, z]]
          in
            Deg4 {m1 = m1, m2 = m2}
          end
      | 5 =>
          let
            (* Canonical Weierstrass degree-5 5x5 skew-symmetric linear matrix M_E(x0..x4):
               Row 0: [  0,        B*x0,  x3 + A*x0,  x4,   -x2 ]
               Row 1: [ -B*x0,     0,    -x2,        -x3,    x1 ]
               Row 2: [-(x3+A*x0), x2,    0,          x1,   -x0 ]
               Row 3: [ -x4,       x3,   -x1,         0,     0  ]
               Row 4: [  x2,      -x1,    x0,         0,     0  ] *)
            fun skewFromUpper (pairs : (int * int * 'a) list) : 'a MatCtx.mat =
              Vector.tabulate (5, fn i =>
                Vector.tabulate (5, fn j =>
                  case List.find (fn (r0, c0, _) => r0 = i andalso c0 = j) pairs of
                    SOME (_, _, v) => v
                  | NONE =>
                      case List.find (fn (r0, c0, _) => r0 = j andalso c0 = i) pairs of
                        SOME (_, _, v) => neg v
                      | NONE => z))
            val m0 = skewFromUpper [(0, 1, bS), (0, 2, aS), (2, 4, neg one)]
            val m1 = skewFromUpper [(1, 4, one), (2, 3, one)]
            val m2 = skewFromUpper [(0, 4, neg one), (1, 2, neg one)]
            val m3 = skewFromUpper [(0, 2, one), (1, 3, neg one)]
            val m4 = skewFromUpper [(0, 3, one)]
          in
            Deg5 {mats = Vector.fromList [m0, m1, m2, m3, m4]}
          end
      | _ => MathError.raiseError (MathError.Domain, "Genus1Model.fromEllipticCurve", "degree must be 2, 3, 4, or 5")
    end

  (* ---- Degree 2 invariants, Hessian, transform, and 2-covering ---- *)

  fun invariantsDeg2IJ (ctx : 'a RingCtx.field_ctx) ({a, b, c, d, e} : 'a deg2) : {i : 'a, j : 'a, disc : 'a} =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val fromI = #fromInt r
      val divF = #divF ctx
      val iVal = sub (add (mul (fromI (IntInf.fromInt 12), mul (a, e)), mul (c, c)),
                      mul (fromI threeI, mul (b, d)))
      val jVal =
        sub (sub (sub (add (mul (fromI (IntInf.fromInt 72), mul (a, mul (c, e))),
                            mul (fromI (IntInf.fromInt 9), mul (b, mul (c, d)))),
                       mul (fromI (IntInf.fromInt 27), mul (a, mul (d, d)))),
                  mul (fromI (IntInf.fromInt 27), mul (mul (b, b), e))),
             mul (fromI twoI, mul (c, mul (c, c))))
      val disc = divF (sub (mul (fromI (IntInf.fromInt 4), mul (iVal, mul (iVal, iVal))), mul (jVal, jVal)),
                       fromI (IntInf.fromInt 27))
    in
      {i = iVal, j = jVal, disc = disc}
    end

  fun cInvariantsDeg2 (ctx : 'a RingCtx.field_ctx, d2 : 'a deg2) : 'a invariants =
    let
      val () = checkCharNot23 ("Genus1Model.cInvariants", ctx)
      val {i, j, ...} = invariantsDeg2IJ ctx d2
      val r = #ring ctx
      val mul = #mul r
      val sub = #sub r
      val fromI = #fromInt r
      val divF = #divF ctx
      val c4 = mul (fromI (IntInf.fromInt 16), i)
      val c6 = mul (fromI (IntInf.fromInt 32), j)
      val c4_3 = mul (c4, mul (c4, c4))
      val disc = divF (sub (c4_3, mul (c6, c6)), fromI (IntInf.fromInt 1728))
      val () =
        if #isZero r disc then
          MathError.raiseError (MathError.Singular, "Genus1Model.cInvariants", "genus-1 model is singular")
        else ()
    in
      {c4 = c4, c6 = c6, disc = disc, j = divF (c4_3, disc)}
    end

  fun hessianDeg2 (ctx : 'a RingCtx.field_ctx, {a, b, c, d, e} : 'a deg2) : 'a deg2 =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val fromI = #fromInt r
      val c2 = fromI twoI
      val c3 = fromI threeI
      val c4 = fromI (IntInf.fromInt 4)
      val c6 = fromI (IntInf.fromInt 6)
      val c8 = fromI (IntInf.fromInt 8)
      val c24 = fromI (IntInf.fromInt 24)
    in
      {a = sub (mul (c3, mul (b, b)), mul (c8, mul (a, c))),
       b = mul (c4, sub (mul (b, c), mul (c6, mul (a, d)))),
       c = mul (c2, sub (sub (mul (c2, mul (c, c)), mul (c24, mul (a, e))), mul (c3, mul (b, d)))),
       d = mul (c4, sub (mul (c, d), mul (c6, mul (b, e)))),
       e = sub (mul (c3, mul (d, d)), mul (c8, mul (c, e)))}
    end

  (* Transform binary quartic g(x, z) by (x, z)^T = U * (x', z')^T and scale by sc *)
  fun transformDeg2 (ctx : 'a RingCtx.field_ctx, {a, b, c, d, e} : 'a deg2, u : 'a MatCtx.mat, sc : 'a) : 'a deg2 =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val z = #zero r
      val u00 = mSub (u, 0, 0) val u01 = mSub (u, 0, 1)
      val u10 = mSub (u, 1, 0) val u11 = mSub (u, 1, 1)
      (* Represent binary form in (s, t) as polynomial in s/t of degree <= 4 *)
      fun polyMul (p : 'a vector, q : 'a vector) : 'a vector =
        let
          val np = Vector.length p
          val nq = Vector.length q
          val arr = Array.array (np + nq - 1, z)
          fun outer i =
            if i >= np then ()
            else
              let
                fun inner j =
                  if j >= nq then ()
                  else
                    (Array.update (arr, i + j, add (Array.sub (arr, i + j), mul (Vector.sub (p, i), Vector.sub (q, j))));
                     inner (j + 1))
              in
                inner 0; outer (i + 1)
              end
        in
          outer 0; Array.vector arr
        end
      val xLin = Vector.fromList [u01, u00]  (* u00*s + u01*t *)
      val zLin = Vector.fromList [u11, u10]  (* u10*s + u11*t *)
      val x2 = polyMul (xLin, xLin)
      val x3 = polyMul (x2, xLin)
      val x4 = polyMul (x2, x2)
      val z2 = polyMul (zLin, zLin)
      val z3 = polyMul (z2, zLin)
      val z4 = polyMul (z2, z2)
      val t4 = x4
      val t3 = polyMul (x3, zLin)
      val t2 = polyMul (x2, z2)
      val t1 = polyMul (xLin, z3)
      val t0 = z4
      fun coeff k =
        let
          val s =
            add (add (add (mul (a, Vector.sub (t4, k)), mul (b, Vector.sub (t3, k))),
                      add (mul (c, Vector.sub (t2, k)), mul (d, Vector.sub (t1, k)))),
                 mul (e, Vector.sub (t0, k)))
        in
          mul (sc, s)
        end
    in
      {a = coeff 4, b = coeff 3, c = coeff 2, d = coeff 1, e = coeff 0}
    end

  (* ---- Degree 3 Aronhold invariants (exact 3x3x3 tensor contraction!), Hessian, transform ---- *)

  val leviCivita3 : (int * int * int * int) list =
    [(0, 1, 2, 1), (1, 2, 0, 1), (2, 0, 1, 1),
     (0, 2, 1, ~1), (2, 1, 0, ~1), (1, 0, 2, ~1)]

  fun deg3ToTensor (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3) : 'a vector =
    let
      val divF = #divF ctx
      val r = #ring ctx
      val c3 = #fromInt r threeI
      val c6 = #fromInt r (IntInf.fromInt 6)
      val t000 = #a d3 val t111 = #b d3 val t222 = #c d3
      val t001 = divF (#a2 d3, c3) val t002 = divF (#a3 d3, c3)
      val t011 = divF (#b1 d3, c3) val t112 = divF (#b3 d3, c3)
      val t022 = divF (#c1 d3, c3) val t122 = divF (#c2 d3, c3)
      val t012 = divF (#m d3, c6)
      fun sort3 (i, j, k) =
        let
          val (a, b) = if i <= j then (i, j) else (j, i)
          val (b', c) = if b <= k then (b, k) else (k, b)
          val (a', b'') = if a <= b' then (a, b') else (b', a)
        in
          (a', b'', c)
        end
    in
      Vector.tabulate (27, fn idx =>
        let
          val i = idx div 9
          val j = (idx div 3) mod 3
          val k = idx mod 3
        in
          case sort3 (i, j, k) of
            (0, 0, 0) => t000
          | (1, 1, 1) => t111
          | (2, 2, 2) => t222
          | (0, 0, 1) => t001
          | (0, 0, 2) => t002
          | (0, 1, 1) => t011
          | (1, 1, 2) => t112
          | (0, 2, 2) => t022
          | (1, 2, 2) => t122
          | _ => t012
        end)
    end

  fun t3Sub (t : 'a vector, i : int, j : int, k : int) : 'a =
    Vector.sub (t, 9 * i + 3 * j + k)

  (* Compute normalized Hessian tildeH = (1/216)*det(d^2 F) as deg3 record *)
  fun tildeHessianDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3) : 'a deg3 =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val f = deg3ToTensor (ctx, d3)
      (* M_F(x) has entry (i, j) = sum_k f_{i,j,k} * x_k.
         tildeH(x) = det(M_F(x)) = sum_{k0,k1,k2} det(f_{*,*,k0}, f_{*,*,k1}, f_{*,*,k2}) x_{k0} x_{k1} x_{k2}
         Wait: expand det(M_F) directly as polynomial in 3 vars (10 coeffs)! *)
      fun linMul ((a0, a1, a2), (b0, b1, b2)) =
        (* Quadratic in (x, y, z): (xx, yy, zz, xy, xz, yz) *)
        (mul (a0, b0), mul (a1, b1), mul (a2, b2),
         add (mul (a0, b1), mul (a1, b0)),
         add (mul (a0, b2), mul (a2, b0)),
         add (mul (a1, b2), mul (a2, b1)))
      fun qSub ((a0, a1, a2, a3, a4, a5), (b0, b1, b2, b3, b4, b5)) =
        (sub (a0, b0), sub (a1, b1), sub (a2, b2), sub (a3, b3), sub (a4, b4), sub (a5, b5))
      fun linQuadMul ((l0, l1, l2), (qxx, qyy, qzz, qxy, qxz, qyz)) : 'a deg3 =
        {a = mul (l0, qxx),
         b = mul (l1, qyy),
         c = mul (l2, qzz),
         a2 = add (mul (l0, qxy), mul (l1, qxx)),
         a3 = add (mul (l0, qxz), mul (l2, qxx)),
         b1 = add (mul (l0, qyy), mul (l1, qxy)),
         b3 = add (mul (l1, qyz), mul (l2, qyy)),
         c1 = add (mul (l0, qzz), mul (l2, qxz)),
         c2 = add (mul (l1, qzz), mul (l2, qyz)),
         m = add (add (mul (l0, qyz), mul (l1, qxz)), mul (l2, qxy))}
      fun d3Add (p : 'a deg3, q : 'a deg3) : 'a deg3 =
        {a = add (#a p, #a q), b = add (#b p, #b q), c = add (#c p, #c q),
         a2 = add (#a2 p, #a2 q), a3 = add (#a3 p, #a3 q),
         b1 = add (#b1 p, #b1 q), b3 = add (#b3 p, #b3 q),
         c1 = add (#c1 p, #c1 q), c2 = add (#c2 p, #c2 q),
         m = add (#m p, #m q)}
      fun d3Sub (p : 'a deg3, q : 'a deg3) : 'a deg3 =
        {a = sub (#a p, #a q), b = sub (#b p, #b q), c = sub (#c p, #c q),
         a2 = sub (#a2 p, #a2 q), a3 = sub (#a3 p, #a3 q),
         b1 = sub (#b1 p, #b1 q), b3 = sub (#b3 p, #b3 q),
         c1 = sub (#c1 p, #c1 q), c2 = sub (#c2 p, #c2 q),
         m = sub (#m p, #m q)}
      fun entry (i, j) = (t3Sub (f, i, j, 0), t3Sub (f, i, j, 1), t3Sub (f, i, j, 2))
      val m00 = entry (0, 0) val m01 = entry (0, 1) val m02 = entry (0, 2)
      val m10 = entry (1, 0) val m11 = entry (1, 1) val m12 = entry (1, 2)
      val m20 = entry (2, 0) val m21 = entry (2, 1) val m22 = entry (2, 2)
      val c0 = linQuadMul (m00, qSub (linMul (m11, m22), linMul (m12, m21)))
      val c1 = linQuadMul (m01, qSub (linMul (m10, m22), linMul (m12, m20)))
      val c2 = linQuadMul (m02, qSub (linMul (m10, m21), linMul (m11, m20)))
    in
      d3Add (d3Sub (c0, c1), c2)
    end

  fun scaleDeg3 (ctx : 'a RingCtx.field_ctx, s : 'a, d3 : 'a deg3) : 'a deg3 =
    let val mul = #mul (#ring ctx) in
      {a = mul (s, #a d3), b = mul (s, #b d3), c = mul (s, #c d3),
       a2 = mul (s, #a2 d3), a3 = mul (s, #a3 d3), b1 = mul (s, #b1 d3),
       b3 = mul (s, #b3 d3), c1 = mul (s, #c1 d3), c2 = mul (s, #c2 d3),
       m = mul (s, #m d3)}
    end

  fun hessianDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3) : 'a deg3 =
    (* Integral Hessian H = -(1/2)*det(d^2 F) = -108 * tildeH *)
    scaleDeg3 (ctx, #fromInt (#ring ctx) (IntInf.fromInt ~108), tildeHessianDeg3 (ctx, d3))

  (* Build 81-entry tensor Q^(u, v)_{i,j,k,l} = sum eps_{a1 b1 i} eps_{a2 b2 j} u_{a1 a2 k} v_{b1 b2 l} *)
  fun buildAronholdQ (ctx : 'a RingCtx.field_ctx, u : 'a vector, v : 'a vector) : 'a vector =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val zero = #zero r
      fun pairsFor idx =
        List.mapPartial (fn (a, b, c, s) => if c = idx then SOME (a, b, s) else NONE) leviCivita3
      val pVec = Vector.tabulate (3, pairsFor)
    in
      Vector.tabulate (81, fn flat =>
        let
          val i = flat div 27
          val j = (flat div 9) mod 3
          val k = (flat div 3) mod 3
          val l = flat mod 3
          val pi = Vector.sub (pVec, i)
          val pj = Vector.sub (pVec, j)
        in
          List.foldl (fn ((a1, b1, s1), acc1) =>
            List.foldl (fn ((a2, b2, s2), acc2) =>
              let
                val prod = mul (t3Sub (u, a1, a2, k), t3Sub (v, b1, b2, l))
              in
                if s1 * s2 > 0 then add (acc2, prod) else sub (acc2, prod)
              end) acc1 pj) zero pi
        end)
    end

  fun contractQQ (ctx : 'a RingCtx.field_ctx, q1 : 'a vector, q2 : 'a vector) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      fun go (flat, acc) =
        if flat >= 81 then acc
        else
          let
            val i = flat div 27
            val j = (flat div 9) mod 3
            val k = (flat div 3) mod 3
            val l = flat mod 3
            val revFlat = 27 * k + 9 * l + 3 * i + j
          in
            go (flat + 1, add (acc, mul (Vector.sub (q1, flat), Vector.sub (q2, revFlat))))
          end
    in
      go (0, #zero r)
    end

  fun cInvariantsDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3) : 'a invariants =
    let
      val () = checkCharNot23 ("Genus1Model.cInvariants", ctx)
      val r = #ring ctx
      val mul = #mul r
      val sub = #sub r
      val fromI = #fromInt r
      val divF = #divF ctx
      val fTens = deg3ToTensor (ctx, d3)
      val hCub = tildeHessianDeg3 (ctx, d3)
      val hTens = deg3ToTensor (ctx, hCub)
      val qff = buildAronholdQ (ctx, fTens, fTens)
      val qfh = buildAronholdQ (ctx, fTens, hTens)
      val rawS = contractQQ (ctx, qff, qff)
      val rawT = contractQQ (ctx, qff, qfh)
      val c4 = mul (fromI (IntInf.fromInt 54), rawS)
      val c6 = mul (fromI (IntInf.fromInt ~5832), rawT)
      val c4_3 = mul (c4, mul (c4, c4))
      val disc = divF (sub (c4_3, mul (c6, c6)), fromI (IntInf.fromInt 1728))
      val () =
        if #isZero r disc then
          MathError.raiseError (MathError.Singular, "Genus1Model.cInvariants", "ternary cubic is singular")
        else ()
    in
      {c4 = c4, c6 = c6, disc = disc, j = divF (c4_3, disc)}
    end

  (* Pullback F'(v) = sc * F(U * v) *)
  fun transformDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3, u : 'a MatCtx.mat, sc : 'a) : 'a deg3 =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val zero = #zero r
      val f = deg3ToTensor (ctx, d3)
      (* f'_{p,q,r} = sum_{i,j,k} f_{i,j,k} * U_{i,p} * U_{j,q} * U_{k,r}
         Factor in 3 O(3^4) passes! *)
      val t1 = Vector.tabulate (27, fn idx =>
        let val p = idx div 9 val j = (idx div 3) mod 3 val k = idx mod 3 in
          add (add (mul (t3Sub (f, 0, j, k), mSub (u, 0, p)),
                    mul (t3Sub (f, 1, j, k), mSub (u, 1, p))),
               mul (t3Sub (f, 2, j, k), mSub (u, 2, p)))
        end)
      val t2 = Vector.tabulate (27, fn idx =>
        let val p = idx div 9 val q = (idx div 3) mod 3 val k = idx mod 3 in
          add (add (mul (t3Sub (t1, p, 0, k), mSub (u, 0, q)),
                    mul (t3Sub (t1, p, 1, k), mSub (u, 1, q))),
               mul (t3Sub (t1, p, 2, k), mSub (u, 2, q)))
        end)
      fun t3 (p, q, s) =
        add (add (mul (t3Sub (t2, p, q, 0), mSub (u, 0, s)),
                  mul (t3Sub (t2, p, q, 1), mSub (u, 1, s))),
             mul (t3Sub (t2, p, q, 2), mSub (u, 2, s)))
      val c3 = #fromInt r threeI
      val c6 = #fromInt r (IntInf.fromInt 6)
      val _ = zero
    in
      scaleDeg3 (ctx, sc, {
        a = t3 (0, 0, 0),
        b = t3 (1, 1, 1),
        c = t3 (2, 2, 2),
        a2 = mul (c3, t3 (0, 0, 1)),
        a3 = mul (c3, t3 (0, 0, 2)),
        b1 = mul (c3, t3 (0, 1, 1)),
        b3 = mul (c3, t3 (1, 1, 2)),
        c1 = mul (c3, t3 (0, 2, 2)),
        c2 = mul (c3, t3 (1, 2, 2)),
        m = mul (c6, t3 (0, 1, 2))
      })
    end

  (* ---- Degree 4 pencil quartic, Fisher covariant Hessian, and transform ---- *)

  fun pencilQuartic (ctx : 'a RingCtx.field_ctx) ({m1, m2} : 'a deg4) : 'a deg2 =
    let
      val () = checkCharNot23 ("Genus1Model.pencilQuartic", ctx)
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val divF = #divF ctx
      val fromI = #fromInt r
      val c4 = fromI (IntInf.fromInt 4)
      fun comb (u, v) =
        Vector.tabulate (4, fn i =>
          Vector.tabulate (4, fn j =>
            add (mul (u, mSub (m1, i, j)), mul (v, mSub (m2, i, j)))))
      fun evalAt (u, v) = mul (c4, det4 (ctx, comb (u, v)))
      val zero = #zero r
      val one = #one r
      val negOne = #neg r one
      val two = fromI twoI
      (* g(u, v) = a*u^4 + b*u^3*v + c*u^2*v^2 + d*u*v^3 + e*v^4 *)
      val a = evalAt (one, zero)
      val e = evalAt (zero, one)
      val p1 = evalAt (one, one)     (* a + b + c + d + e *)
      val pm1 = evalAt (one, negOne) (* a - b + c - d + e *)
      val p2 = evalAt (two, one)     (* 16a + 8b + 4c + 2d + e *)
      val c2 = fromI twoI
      val c6 = fromI (IntInf.fromInt 6)
      (* p1 + pm1 = 2*(a + c + e) => c = (p1 + pm1)/2 - a - e *)
      val c = sub (sub (divF (add (p1, pm1), c2), a), e)
      (* p1 - pm1 = 2*(b + d) => b + d = (p1 - pm1)/2 *)
      val bPlusD = divF (sub (p1, pm1), c2)
      (* p2 - 16a - 4c - e = 8b + 2d = 6b + 2(b + d) *)
      val rem2 = sub (sub (sub (p2, mul (fromI (IntInf.fromInt 16), a)), mul (c4, c)), e)
      val b = divF (sub (rem2, mul (c2, bPlusD)), c6)
      val d = sub (bPlusD, b)
    in
      {a = a, b = b, c = c, d = d, e = e}
    end

  fun cInvariantsDeg4 (ctx : 'a RingCtx.field_ctx, d4 : 'a deg4) : 'a invariants =
    cInvariantsDeg2 (ctx, pencilQuartic ctx d4)

  (* Extract adj(u*M1 + v*M2) = A0*u^3 + A1*u^2*v + A2*u*v^2 + A3*v^3 *)
  fun deg4AdjugateCoeffs (ctx : 'a RingCtx.field_ctx, {m1, m2} : 'a deg4)
      : 'a MatCtx.mat * 'a MatCtx.mat * 'a MatCtx.mat * 'a MatCtx.mat =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val divF = #divF ctx
      val fromI = #fromInt r
      val one = #one r
      val negOne = #neg r one
      val two = fromI twoI
      val c2 = two
      val c6 = fromI (IntInf.fromInt 6)
      fun comb (u, v) =
        Vector.tabulate (4, fn i =>
          Vector.tabulate (4, fn j =>
            add (mul (u, mSub (m1, i, j)), mul (v, mSub (m2, i, j)))))
      val a0 = adj4 (ctx, m1)
      val a3 = adj4 (ctx, m2)
      val ap1 = adj4 (ctx, comb (one, one))
      val am1 = adj4 (ctx, comb (one, negOne))
      (* ap1 = a0 + a1 + a2 + a3, am1 = a0 - a1 + a2 - a3
         => a2 = (ap1 + am1)/2 - a0, a1 = (ap1 - am1)/2 - a3 *)
      val a2 = Vector.tabulate (4, fn i =>
        Vector.tabulate (4, fn j =>
          sub (divF (add (mSub (ap1, i, j), mSub (am1, i, j)), c2), mSub (a0, i, j))))
      val a1 = Vector.tabulate (4, fn i =>
        Vector.tabulate (4, fn j =>
          sub (divF (sub (mSub (ap1, i, j), mSub (am1, i, j)), c2), mSub (a3, i, j))))
      val _ = c6
    in
      (a0, a1, a2, a3)
    end

  (* Tom Fisher's exact SL_2 x SL_4-equivariant Hessian pair (T1, T2) for degree 4! *)
  fun hessianDeg4 (ctx : 'a RingCtx.field_ctx, d4 as {m1, m2} : 'a deg4) : 'a deg4 =
    let
      val r = #ring ctx
      val c3 = #fromInt r threeI
      val (a0, a1, a2, a3) = deg4AdjugateCoeffs (ctx, d4)
      fun mm (x, y) = MatCtx.mul r (x, y)
      fun mmm (x, y, z) = mm (x, mm (y, z))
      fun addM (x, y) = MatCtx.add r (x, y)
      fun subM (x, y) = MatCtx.subMat r (x, y)
      val t1 = addM (subM (scaleMat (ctx, c3, mmm (m2, a0, m2)),
                           addM (mmm (m1, a1, m2), mmm (m2, a1, m1))),
                     mmm (m1, a2, m1))
      val t2 = addM (subM (mmm (m2, a1, m2),
                           addM (mmm (m1, a2, m2), mmm (m2, a2, m1))),
                     scaleMat (ctx, c3, mmm (m1, a3, m1)))
    in
      {m1 = t1, m2 = t2}
    end

  fun transformDeg4 (ctx : 'a RingCtx.field_ctx, {m1, m2} : 'a deg4, u : 'a MatCtx.mat, gOpt : 'a MatCtx.mat option, sc : 'a) : 'a deg4 =
    let
      val r = #ring ctx
      val ut = MatCtx.transpose u
      val q1 = MatCtx.mul r (ut, MatCtx.mul r (m1, u))
      val q2 = MatCtx.mul r (ut, MatCtx.mul r (m2, u))
      val (r1, r2) =
        case gOpt of
          NONE => (q1, q2)
        | SOME g =>
            (MatCtx.add r (scaleMat (ctx, mSub (g, 0, 0), q1), scaleMat (ctx, mSub (g, 0, 1), q2)),
             MatCtx.add r (scaleMat (ctx, mSub (g, 1, 0), q1), scaleMat (ctx, mSub (g, 1, 1), q2)))
    in
      {m1 = scaleMat (ctx, sc, r1), m2 = scaleMat (ctx, sc, r2)}
    end

  (* ---- Degree 5: 5x5 skew-symmetric Pfaffians, Darboux projection, exact invariants ---- *)

  fun evalDeg5Mat (ctx : 'a RingCtx.field_ctx, {mats} : 'a deg5, x : 'a vector) : 'a MatCtx.mat =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val zero = #zero r
    in
      Vector.tabulate (5, fn i =>
        Vector.tabulate (5, fn j =>
          let
            fun sumK (k, acc) =
              if k >= 5 then acc
              else sumK (k + 1, add (acc, mul (Vector.sub (x, k), mSub (Vector.sub (mats, k), i, j))))
          in
            sumK (0, zero)
          end))
    end

  (* 4x4 Pfaffian of skew matrix obtained by deleting row/col delIdx from 5x5 matrix m *)
  fun pfaffian4At (ctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat, delIdx : int) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val idxs = Vector.fromList (List.filter (fn i => i <> delIdx) [0, 1, 2, 3, 4])
      fun a (p, q) = mSub (m, Vector.sub (idxs, p), Vector.sub (idxs, q))
      val pf = add (sub (mul (a (0, 1), a (2, 3)), mul (a (0, 2), a (1, 3))), mul (a (0, 3), a (1, 2)))
    in
      if delIdx mod 2 = 0 then pf else #neg r pf
    end

  (* Return the 5 symmetric 5x5 matrices representing the 4x4 Pfaffian quadrics P_0..P_4 *)
  fun pfaffians (ctx : 'a RingCtx.field_ctx) (d5 : 'a deg5) : 'a MatCtx.mat vector =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val half = #inv ctx (#fromInt r twoI)
      val zero = #zero r
      val one = #one r
      fun basisVec k = Vector.tabulate (5, fn i => if i = k then one else zero)
      fun sumVec (i, j) = Vector.tabulate (5, fn k => if k = i orelse k = j then one else zero)
    in
      Vector.tabulate (5, fn delIdx =>
        let
          val diag = Vector.tabulate (5, fn i => pfaffian4At (ctx, evalDeg5Mat (ctx, d5, basisVec i), delIdx))
          fun entry (i, j) =
            if i = j then Vector.sub (diag, i)
            else
              let
                val vSum = pfaffian4At (ctx, evalDeg5Mat (ctx, d5, sumVec (i, j)), delIdx)
                val cross = sub (sub (vSum, Vector.sub (diag, i)), Vector.sub (diag, j))
              in
                mul (half, cross)
              end
        in
          Vector.tabulate (5, fn i => Vector.tabulate (5, fn j => if i <= j then entry (i, j) else entry (j, i)))
        end)
    end

  fun transformDeg5 (ctx : 'a RingCtx.field_ctx, {mats} : 'a deg5, u : 'a MatCtx.mat, gOpt : 'a MatCtx.mat option, sc : 'a) : 'a deg5 =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val zero = #zero r
      (* Variable substitution x = U * x': new matrix k is sum_l U_{l, k} * mats[l] *)
      val varSubst = Vector.tabulate (5, fn k =>
        Vector.tabulate (5, fn i =>
          Vector.tabulate (5, fn j =>
            let
              fun sumL (l, acc) =
                if l >= 5 then acc
                else sumL (l + 1, add (acc, mul (mSub (u, l, k), mSub (Vector.sub (mats, l), i, j))))
            in
              sumL (0, zero)
            end)))
      val mats' =
        case gOpt of
          NONE => Vector.map (fn m => scaleMat (ctx, sc, m)) varSubst
        | SOME g =>
            let val gt = MatCtx.transpose g in
              Vector.map (fn m => scaleMat (ctx, sc, MatCtx.mul r (g, MatCtx.mul r (m, gt)))) varSubst
            end
    in
      {mats = mats'}
    end

  (* Given a smooth point P on degree-5 model d5 over field ctx, project from P via Darboux congruence
     to a degree-4 model and normalize by exact GL_5 x GL_5 weights (det g1)^8 (det g2)^4! *)
  fun cInvariantsDeg5FromPoint (ctx : 'a RingCtx.field_ctx, d5 : 'a deg5, pt : 'a vector) : 'a invariants =
    let
      val r = #ring ctx
      val zero = #zero r
      val one = #one r
      val neg = #neg r
      val mul = #mul r
      val sub = #sub r
      val divF = #divF ctx
      val isZ = #isZero r

      (* Build g2 in GL_5 whose last column (col 4) is pt *)
      fun findNz k =
        if k >= 5 then MathError.raiseError (MathError.Domain, "Genus1Model.cInvariants", "zero point on degree-5 model")
        else if not (isZ (Vector.sub (pt, k))) then k
        else findNz (k + 1)
      val nzIdx = findNz 0
      val otherIdxs = Vector.fromList (List.filter (fn i => i <> nzIdx) [0, 1, 2, 3, 4])
      val g2 = Vector.tabulate (5, fn row =>
        Vector.tabulate (5, fn col =>
          if col = 4 then Vector.sub (pt, row)
          else if row = Vector.sub (otherIdxs, col) then one
          else zero))
      val detG2 = MatCtx.det ctx g2

      (* Compute M(pt) (skew-symmetric 5x5 of rank 2!) and put it in Darboux form E_{01} - E_{10} via g1 * M(pt) * g1^T *)
      val mp = evalDeg5Mat (ctx, d5, pt)
      fun findPivot (i, j) =
        if i >= 5 then NONE
        else if j >= 5 then findPivot (i + 1, i + 2)
        else if not (isZ (mSub (mp, i, j))) then SOME (i, j)
        else findPivot (i, j + 1)
      val (p0, p1) =
        case findPivot (0, 1) of
          SOME pr => pr
        | NONE => MathError.raiseError (MathError.Singular, "Genus1Model.cInvariants", "singular point on degree-5 model")
      val pivVal = mSub (mp, p0, p1)
      val invPiv = #inv ctx pivVal
      val restRows = Vector.fromList (List.filter (fn k => k <> p0 andalso k <> p1) [0, 1, 2, 3, 4])
      (* Step 1: permute (p0, p1, rest...) to (0, 1, 2, 3, 4) and scale row 1 by 1/pivVal *)
      val pPerm = Vector.tabulate (5, fn row =>
        Vector.tabulate (5, fn col =>
          if row = 0 then (if col = p0 then one else zero)
          else if row = 1 then (if col = p1 then invPiv else zero)
          else if col = Vector.sub (restRows, row - 2) then one
          else zero))
      val mp1 = MatCtx.mul r (pPerm, MatCtx.mul r (mp, MatCtx.transpose pPerm))
      (* Now mp1[0, 1] = 1, mp1[1, 0] = -1. Eliminate entries (k, 0) and (k, 1) for k >= 2:
         row_k' = row_k - mp1[k, 1]*row_0 + mp1[k, 0]*row_1 *)
      val elim = Vector.tabulate (5, fn row =>
        Vector.tabulate (5, fn col =>
          if row = col then one
          else if row >= 2 andalso col = 0 then neg (mSub (mp1, row, 1))
          else if row >= 2 andalso col = 1 then mSub (mp1, row, 0)
          else zero))
      val g1 = MatCtx.mul r (elim, pPerm)
      val detG1 = MatCtx.det ctx g1
      (* Transform d5 by (u = g2, g = g1): now M'(e_4) = E_{01} - E_{10} *)
      val d5' = transformDeg5 (ctx, d5, g2, SOME g1, one)
      val pfs = pfaffians ctx d5'
      (* Delete row/col 4 from the 5x5 matrices of Pfaffians 0 and 1 (independent of x_4!) *)
      fun restrict4 m = Vector.tabulate (4, fn i => Vector.tabulate (4, fn j => mSub (m, i, j)))
      val q0 = restrict4 (Vector.sub (pfs, 0))
      val q1 = restrict4 (Vector.sub (pfs, 1))
      val inv4 = cInvariantsDeg4 (ctx, {m1 = q0, m2 = q1})
      val w4 = mul (RingCtx.pow r (detG1, IntInf.fromInt 8), RingCtx.pow r (detG2, IntInf.fromInt 4))
      val w6 = mul (RingCtx.pow r (detG1, IntInf.fromInt 12), RingCtx.pow r (detG2, IntInf.fromInt 6))
      val c4 = divF (#c4 inv4, w4)
      val c6 = divF (#c6 inv4, w6)
      val c4_3 = mul (c4, mul (c4, c4))
      val disc = divF (sub (c4_3, mul (c6, c6)), #fromInt r (IntInf.fromInt 1728))
    in
      {c4 = c4, c6 = c6, disc = disc, j = divF (c4_3, disc)}
    end

  fun isPointOnDeg5 (ctx : 'a RingCtx.field_ctx, d5 : 'a deg5, pt : 'a vector) : bool =
    let
      val isZ = #isZero (#ring ctx)
    in
      not (Vector.all isZ pt) andalso
      let val mp = evalDeg5Mat (ctx, d5, pt) in
        isZ (pfaffian4At (ctx, mp, 0)) andalso
        isZ (pfaffian4At (ctx, mp, 1)) andalso
        isZ (pfaffian4At (ctx, mp, 2)) andalso
        isZ (pfaffian4At (ctx, mp, 3)) andalso
        isZ (pfaffian4At (ctx, mp, 4))
      end
    end

  fun findSimplePointDeg5 (ctx : 'a RingCtx.field_ctx, d5 : 'a deg5) : 'a vector option =
    let
      val r = #ring ctx
      val z = #zero r
      val one = #one r
      val negOne = #neg r one
      val basisPts = List.tabulate (5, fn k => Vector.tabulate (5, fn i => if i = k then one else z))
      val pairPts = List.concat (List.tabulate (5, fn i =>
        List.concat (List.tabulate (5, fn j =>
          if j <= i then []
          else [Vector.tabulate (5, fn k => if k = i orelse k = j then one else z),
                Vector.tabulate (5, fn k => if k = i then one else if k = j then negOne else z)]))))
      (* Also check kernels of each Pfaffian matrix (singular quadrics in the pencil) *)
      val pfs = pfaffians ctx d5
      val kerPts = List.concat (List.tabulate (5, fn k =>
        let val km = MatCtx.ker ctx (Vector.sub (pfs, k)) in
          List.tabulate (Vector.length km, fn rIdx => Vector.sub (km, rIdx))
        end))
    in
      List.find (fn pt => isPointOnDeg5 (ctx, d5, pt)) (basisPts @ kerPts @ pairPts)
    end

  (* General degree-5 invariants via hyperplane section F4 Groebner basis + algebraic extension L = K[alpha]/(f)! *)
  fun cInvariantsDeg5General (ctx : 'a RingCtx.field_ctx,
                              factorBase : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
                              d5 : 'a deg5) : 'a invariants =
    case findSimplePointDeg5 (ctx, d5) of
      SOME pt => cInvariantsDeg5FromPoint (ctx, d5, pt)
    | NONE =>
        let
          (* Intersect C subset P^4 with a hyperplane H and affine chart to get a degree-5 0-dim ideal in 3 vars *)
          val r = #ring ctx
          val zero = #zero r
          val one = #one r
          val fromI = #fromInt r
          val pfs = pfaffians ctx d5
          val spec3 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
          val lexRing : GroebnerCtx.ring = {spec = spec3, order = GroebnerCtx.Lex}

          (* Try hyperplanes x_skip = 0, chart x_one = 1 *)
          fun quadToPoly3 (qMat : 'a MatCtx.mat, skipVar : int, oneVar : int) : 'a GroebnerCtx.poly =
            let
              val freeVars = Vector.fromList (List.filter (fn k => k <> skipVar andalso k <> oneVar) [0, 1, 2, 3, 4])
              (* Map original coordinate idx in {0..4} to monomial (either 0, 1, x, y, or z) *)
              fun varMono idx =
                if idx = oneVar then SOME (Vector.fromList [0, 0, 0])
                else if idx = Vector.sub (freeVars, 0) then SOME (Vector.fromList [1, 0, 0])
                else if idx = Vector.sub (freeVars, 1) then SOME (Vector.fromList [0, 1, 0])
                else if idx = Vector.sub (freeVars, 2) then SOME (Vector.fromList [0, 0, 1])
                else NONE
              fun addMono (m1, m2) = Vector.tabulate (3, fn i => Vector.sub (m1, i) + Vector.sub (m2, i))
              val terms = List.concat (List.tabulate (5, fn i =>
                List.mapPartial (fn j =>
                  let val c = mSub (qMat, i, j) in
                    if #isZero r c then NONE
                    else
                      case (varMono i, varMono j) of
                        (SOME mi, SOME mj) => SOME (c, addMono (mi, mj))
                      | _ => NONE
                  end) [0, 1, 2, 3, 4]))
            in
              GroebnerCtx.fromMPoly r (lexRing, MPoly.fromTerms r (spec3, terms))
            end

          fun trySlice (skipVar, oneVar) : 'a invariants option =
            let
              val gens = List.tabulate (5, fn k => quadToPoly3 (Vector.sub (pfs, k), skipVar, oneVar))
              val bdg = CommAlgBudget.strict16MiB
            in
              case F4.groebner bdg F4.defaultOptions ctx (lexRing, gens) of
                MathError.Undetermined _ => NONE
              | MathError.Decided {basis, ...} =>
                  let
                    val mps = List.map (GroebnerCtx.toMPoly r) basis
                    (* Look for univariate polynomial in z (var index 2) of degree >= 1 *)
                    fun isUniZ p =
                      not (MPoly.isZero p) andalso
                      MPoly.degreeIn (p, 0) = 0 andalso MPoly.degreeIn (p, 1) = 0 andalso MPoly.degreeIn (p, 2) >= 1
                  in
                    case List.find isUniZ mps of
                      NONE => NONE
                    | SOME pz =>
                        let
                          val degZ = MPoly.degreeIn (pz, 2)
                          val arr = Array.array (degZ + 1, zero)
                          val () = List.app (fn (c, mo) => Array.update (arr, Vector.sub (mo, 2), c)) (MPoly.toTerms pz)
                          val uniZ = PolyCtx.normalize r (Array.vector arr)
                          val (_, facs) = factorBase uniZ
                          val (minF, _) = List.hd facs
                          (* Build extension field L = K[alpha]/(minF) *)
                          val extCtx = PolyCtx.algExtFieldCtx ctx (minF, "a")
                          val extR = #ring extCtx
                          fun liftC c : 'a PolyCtx.poly = if #isZero r c then Vector.fromList [] else Vector.fromList [c]
                          val alpha : 'a PolyCtx.poly =
                            if PolyCtx.degree minF = 1 then
                              liftC (#neg r (#divF ctx (Vector.sub (minF, 0), Vector.sub (minF, 1))))
                            else Vector.fromList [zero, one]
                          (* Recover x(alpha) and y(alpha) from the Lex Groebner basis! *)
                          fun extractLinear (varIdx : int) : 'a PolyCtx.poly option =
                            let
                              fun isLin p =
                                MPoly.degreeIn (p, varIdx) = 1 andalso
                                (varIdx = 1 orelse MPoly.degreeIn (p, 1) = 0) andalso
                                (varIdx = 0 orelse MPoly.degreeIn (p, 0) = 0)
                            in
                              case List.find isLin mps of
                                NONE => NONE
                              | SOME p =>
                                  let
                                    (* p = c1(z)*var + c0(z) = 0 => var = -c0(alpha)/c1(alpha) *)
                                    val (c0, c1) = List.foldl (fn ((cf, mo), (a0, a1)) =>
                                      let
                                        val degA = Vector.sub (mo, 2)
                                        val term = #mul extR (liftC cf, RingCtx.pow extR (alpha, IntInf.fromInt degA))
                                      in
                                        if Vector.sub (mo, varIdx) = 1 then (a0, #add extR (a1, term))
                                        else (#add extR (a0, term), a1)
                                      end) (#zero extR, #zero extR) (MPoly.toTerms p)
                                  in
                                    if #isZero extR c1 then NONE
                                    else SOME (#neg extR (#divF extCtx (c0, c1)))
                                  end
                            end
                        in
                          case (extractLinear 1, extractLinear 0) of
                            (SOME yVal, SOME xVal) =>
                              let
                                val freeVars = Vector.fromList (List.filter (fn k => k <> skipVar andalso k <> oneVar) [0, 1, 2, 3, 4])
                                val ptL = Vector.tabulate (5, fn idx =>
                                  if idx = skipVar then #zero extR
                                  else if idx = oneVar then #one extR
                                  else if idx = Vector.sub (freeVars, 0) then xVal
                                  else if idx = Vector.sub (freeVars, 1) then yVal
                                  else alpha)
                                val d5L : 'a PolyCtx.poly deg5 = {
                                  mats = Vector.map (fn m => Vector.map (fn row => Vector.map liftC row) m) (#mats d5)
                                }
                              in
                                if not (isPointOnDeg5 (extCtx, d5L, ptL)) then NONE
                                else
                                  let
                                    val invL = cInvariantsDeg5FromPoint (extCtx, d5L, ptL)
                                    fun toBase (p : 'a PolyCtx.poly) : 'a =
                                      if Vector.length p = 0 then zero else Vector.sub (p, 0)
                                  in
                                    SOME {c4 = toBase (#c4 invL),
                                          c6 = toBase (#c6 invL),
                                          disc = toBase (#disc invL),
                                          j = toBase (#j invL)}
                                  end
                              end
                          | _ => NONE
                        end
                  end
            end

          val slices = [(0, 4), (4, 0), (1, 4), (2, 4), (3, 4), (0, 3), (0, 2), (0, 1)]
          fun search [] =
                MathError.raiseError (MathError.Unsupported, "Genus1Model.cInvariants",
                  "could not find hyperplane section point on degree-5 model")
            | search ((s, oV) :: rest) =
                (case trySlice (s, oV) of
                   SOME inv => inv
                 | NONE => search rest)
          val _ = fromI
        in
          search slices
        end

  fun cInvariants (ctx : 'a RingCtx.field_ctx) (m : 'a model) : 'a invariants =
    case m of
      Deg2 d2 => cInvariantsDeg2 (ctx, d2)
    | Deg3 d3 => cInvariantsDeg3 (ctx, d3)
    | Deg4 d4 => cInvariantsDeg4 (ctx, d4)
    | Deg5 d5 =>
        (case findSimplePointDeg5 (ctx, d5) of
           SOME pt => cInvariantsDeg5FromPoint (ctx, d5, pt)
         | NONE =>
             MathError.raiseError (MathError.Unsupported, "Genus1Model.cInvariants",
               "use cInvariantsQ or cInvariantsFf for general degree-5 models without a simple rational point"))

  fun cInvariantsQ (m : Rational.t model) : Rational.t invariants =
    case m of
      Deg5 d5 =>
        let
          fun factorQ p =
            let val (lc, facs) = PolyFactor.factorRatPoly (RatPoly.fromCoeffs p) in
              (lc, List.map (fn (fi, e) => (RatPoly.toCoeffs fi, e)) facs)
            end
        in
          cInvariantsDeg5General (RingCtx.ratFieldCtx, factorQ, d5)
        end
    | _ => cInvariants RingCtx.ratFieldCtx m

  fun cInvariantsFf (ff : FiniteField.field, m : FiniteField.elt model) : FiniteField.elt invariants =
    let
      val ctx = FiniteField.fieldCtx ff
      val () = checkCharNot23 ("Genus1Model.cInvariantsFf", ctx)
    in
      case m of
        Deg5 d5 => cInvariantsDeg5General (ctx, PolyCtx.factorFiniteField (FiniteField.finiteFieldCtx ff), d5)
      | _ => cInvariants ctx m
    end

  fun hessian (ctx : 'a RingCtx.field_ctx) (m : 'a model) : 'a model =
    let val () = checkCharNot23 ("Genus1Model.hessian", ctx) in
      case m of
        Deg2 d2 => Deg2 (hessianDeg2 (ctx, d2))
      | Deg3 d3 => Deg3 (hessianDeg3 (ctx, d3))
      | Deg4 d4 => Deg4 (hessianDeg4 (ctx, d4))
      | Deg5 _ => MathError.raiseError (MathError.Unsupported, "Genus1Model.hessian", "Hessian is defined for degrees 2, 3, and 4")
    end

  fun jacobian (ctx : 'a RingCtx.field_ctx) (m : 'a model) : 'a Ell.weierstrass =
    let
      val {c4, c6, ...} = cInvariants ctx m
      val r = #ring ctx
      val z = #zero r
      val mul = #mul r
      val fromI = #fromInt r
    in
      {a1 = z, a2 = z, a3 = z,
       a4 = mul (fromI (IntInf.fromInt ~27), c4),
       a6 = mul (fromI (IntInf.fromInt ~54), c6)}
    end

  fun jacobianQ (m : Rational.t model) : Ell.curve_q =
    let
      val {c4, c6, ...} = cInvariantsQ m
      val w = {a1 = Rational.zero, a2 = Rational.zero, a3 = Rational.zero,
               a4 = Rational.* (Rational.fromInt ~27, c4),
               a6 = Rational.* (Rational.fromInt ~54, c6)}
    in
      Ell.initQ {model = w, prec = 64}
    end

  fun applyTransform (ctx : 'a RingCtx.field_ctx) ({u, g, scale} : 'a transform, m : 'a model) : 'a model =
    case m of
      Deg2 d2 => Deg2 (transformDeg2 (ctx, d2, u, scale))
    | Deg3 d3 => Deg3 (transformDeg3 (ctx, d3, u, scale))
    | Deg4 d4 => Deg4 (transformDeg4 (ctx, d4, u, g, scale))
    | Deg5 d5 => Deg5 (transformDeg5 (ctx, d5, u, g, scale))

  fun isEquivalent (ctx : 'a RingCtx.field_ctx) (m1 : 'a model, m2 : 'a model) : bool =
    if degree m1 <> degree m2 then false
    else
      let
        val i1 = cInvariants ctx m1
        val i2 = cInvariants ctx m2
        val r = #ring ctx
        val eq = #equal r
        val isZ = #isZero r
        val mul = #mul r
        val divF = #divF ctx
      in
        if not (eq (#j i1, #j i2)) then false
        else if not (isZ (#c4 i1)) andalso not (isZ (#c6 i1)) then
          (* u^2 = (c6_2 / c6_1) / (c4_2 / c4_1) must satisfy (u^2)^2 = c4_2 / c4_1 *)
          let
            val r4 = divF (#c4 i2, #c4 i1)
            val r6 = divF (#c6 i2, #c6 i1)
            val u2 = divF (r6, r4)
          in
            eq (mul (u2, u2), r4) andalso eq (mul (u2, mul (u2, u2)), r6)
          end
        else true
      end

  (* ---- Exact n-Covering Maps C -> E : Y^2 = X^3 - 27*c4*X - 54*c6 for n = 2, 3, 4 ---- *)

  fun evalDeg2 (ctx : 'a RingCtx.field_ctx, {a, b, c, d, e} : 'a deg2, x : 'a, z : 'a) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val x2 = mul (x, x) val x3 = mul (x2, x) val x4 = mul (x2, x2)
      val z2 = mul (z, z) val z3 = mul (z2, z) val z4 = mul (z2, z2)
    in
      add (add (add (mul (a, x4), mul (b, mul (x3, z))), add (mul (c, mul (x2, z2)), mul (d, mul (x, z3)))), mul (e, z4))
    end

  fun derivDeg2 (ctx : 'a RingCtx.field_ctx, {a, b, c, d, e} : 'a deg2, x : 'a, z : 'a) : 'a * 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val fromI = #fromInt r
      val c2 = fromI twoI val c3 = fromI threeI val c4 = fromI (IntInf.fromInt 4)
      val x2 = mul (x, x) val x3 = mul (x2, x)
      val z2 = mul (z, z) val z3 = mul (z2, z)
      val gx = add (add (mul (c4, mul (a, x3)), mul (c3, mul (b, mul (x2, z)))),
                    add (mul (c2, mul (c, mul (x, z2))), mul (d, z3)))
      val gz = add (add (mul (b, x3), mul (c2, mul (c, mul (x2, z)))),
                    add (mul (c3, mul (d, mul (x, z2))), mul (c4, mul (e, z3))))
    in
      (gx, gz)
    end

  fun nCoveringDeg2 (ctx : 'a RingCtx.field_ctx, d2 : 'a deg2, x : 'a, y : 'a, z : 'a) : 'a Ell.point =
    let
      val r = #ring ctx
      val mul = #mul r
      val sub = #sub r
      val divF = #divF ctx
      val fromI = #fromInt r
      val gVal = evalDeg2 (ctx, d2, x, z)
      val () =
        if not (#equal r (mul (y, y), gVal)) then
          MathError.raiseError (MathError.Domain, "Genus1Model.nCovering", "point does not satisfy y^2 = g(x, z)")
        else ()
    in
      if #isZero r y then Ell.Inf
      else
        let
          val h = hessianDeg2 (ctx, d2)
          val hVal = evalDeg2 (ctx, h, x, z)
          val (gx, gz) = derivDeg2 (ctx, d2, x, z)
          val (hx, hz) = derivDeg2 (ctx, h, x, z)
          val y2 = mul (y, y)
          val y3 = mul (y2, y)
          val jac = sub (mul (gx, hz), mul (gz, hx))
          val xE = divF (mul (fromI threeI, hVal), y2)
          val yE = divF (mul (fromI (IntInf.fromInt ~9), jac), mul (fromI (IntInf.fromInt 4), y3))
        in
          Ell.Affine (xE, yE)
        end
    end

  fun evalDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3, x : 'a, y : 'a, z : 'a) : 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val x2 = mul (x, x) val y2 = mul (y, y) val z2 = mul (z, z)
    in
      add (add (add (mul (#a d3, mul (x2, x)), mul (#b d3, mul (y2, y))),
                add (mul (#c d3, mul (z2, z)), mul (#a2 d3, mul (x2, y)))),
           add (add (mul (#a3 d3, mul (x2, z)), mul (#b1 d3, mul (x, y2))),
                add (add (mul (#b3 d3, mul (y2, z)), mul (#c1 d3, mul (x, z2))),
                     add (mul (#c2 d3, mul (y, z2)), mul (#m d3, mul (x, mul (y, z)))))))
    end

  fun gradDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3, x : 'a, y : 'a, z : 'a) : 'a * 'a * 'a =
    let
      val r = #ring ctx
      val add = #add r
      val mul = #mul r
      val c2 = #fromInt r twoI
      val c3 = #fromInt r threeI
      val x2 = mul (x, x) val y2 = mul (y, y) val z2 = mul (z, z)
      val fx = add (add (mul (c3, mul (#a d3, x2)), mul (c2, mul (#a2 d3, mul (x, y)))),
                    add (add (mul (c2, mul (#a3 d3, mul (x, z))), mul (#b1 d3, y2)),
                         add (mul (#c1 d3, z2), mul (#m d3, mul (y, z)))))
      val fy = add (add (mul (c3, mul (#b d3, y2)), mul (#a2 d3, x2)),
                    add (add (mul (c2, mul (#b1 d3, mul (x, y))), mul (c2, mul (#b3 d3, mul (y, z)))),
                         add (mul (#c2 d3, z2), mul (#m d3, mul (x, z)))))
      val fz = add (add (mul (c3, mul (#c d3, z2)), mul (#a3 d3, x2)),
                    add (add (mul (#b3 d3, y2), mul (c2, mul (#c1 d3, mul (x, z)))),
                         add (mul (c2, mul (#c2 d3, mul (y, z))), mul (#m d3, mul (x, y)))))
    in
      (fx, fy, fz)
    end

  fun nCoveringDeg3 (ctx : 'a RingCtx.field_ctx, d3 : 'a deg3, x : 'a, y : 'a, z : 'a) : 'a Ell.point =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val neg = #neg r
      val mul = #mul r
      val divF = #divF ctx
      val fromI = #fromInt r
      val () =
        if not (#isZero r (evalDeg3 (ctx, d3, x, y, z))) then
          MathError.raiseError (MathError.Domain, "Genus1Model.nCovering", "point does not lie on cubic")
        else ()
      val hCub = tildeHessianDeg3 (ctx, d3)
      val hVal = evalDeg3 (ctx, hCub, x, y, z)
    in
      if #isZero r hVal then Ell.Inf
      else
        let
          val fTens = deg3ToTensor (ctx, d3)
          val hTens = deg3ToTensor (ctx, hCub)
          (* Build M_F(x, y, z) and its adjugate symbolically as MPoly in (x, y, z) to get exact grad(tildeTheta)! *)
          val spec3 : MPoly.ring_spec = {vars = Vector.fromList ["x", "y", "z"]}
          val mpR = MPoly.ringCtx (r, spec3)
          val vx = MPoly.var r (spec3, 0)
          val vy = MPoly.var r (spec3, 1)
          val vz = MPoly.var r (spec3, 2)
          fun lin3 (a0, a1, a2) =
            MPoly.add r (MPoly.add r (MPoly.scale r (a0, vx), MPoly.scale r (a1, vy)), MPoly.scale r (a2, vz))
          fun mEntry (i, j) = lin3 (t3Sub (fTens, i, j, 0), t3Sub (fTens, i, j, 1), t3Sub (fTens, i, j, 2))
          val m00 = mEntry (0, 0) val m01 = mEntry (0, 1) val m02 = mEntry (0, 2)
          val m10 = mEntry (1, 0) val m11 = mEntry (1, 1) val m12 = mEntry (1, 2)
          val m20 = mEntry (2, 0) val m21 = mEntry (2, 1) val m22 = mEntry (2, 2)
          fun mpSub (p, q) = MPoly.sub r (p, q)
          fun mpAdd (p, q) = MPoly.add r (p, q)
          fun mpMul (p, q) = MPoly.mul r (p, q)
          val adj00 = mpSub (mpMul (m11, m22), mpMul (m12, m21))
          val adj01 = mpSub (mpMul (m02, m21), mpMul (m01, m22))
          val adj02 = mpSub (mpMul (m01, m12), mpMul (m02, m11))
          val adj11 = mpSub (mpMul (m00, m22), mpMul (m02, m20))
          val adj12 = mpSub (mpMul (m02, m10), mpMul (m00, m12))
          val adj22 = mpSub (mpMul (m00, m11), mpMul (m01, m10))

          (* Build H(x, y, z) as MPoly and its gradient *)
          fun deg3ToMPoly (c : 'a deg3) =
            MPoly.fromTerms r (spec3, [
              (#a c, Vector.fromList [3, 0, 0]), (#b c, Vector.fromList [0, 3, 0]), (#c c, Vector.fromList [0, 0, 3]),
              (#a2 c, Vector.fromList [2, 1, 0]), (#a3 c, Vector.fromList [2, 0, 1]), (#b1 c, Vector.fromList [1, 2, 0]),
              (#b3 c, Vector.fromList [0, 2, 1]), (#c1 c, Vector.fromList [1, 0, 2]), (#c2 c, Vector.fromList [0, 1, 2]),
              (#m c, Vector.fromList [1, 1, 1])])
          val hMp = deg3ToMPoly hCub
          val hx = MPoly.deriv r (hMp, 0)
          val hy = MPoly.deriv r (hMp, 1)
          val hz = MPoly.deriv r (hMp, 2)
          (* tildeTheta = - (hx, hy, hz) * adj(M_F) * (hx, hy, hz)^T *)
          val twoP = MPoly.const r (spec3, fromI twoI)
          val quadForm =
            mpAdd (mpAdd (mpAdd (mpMul (adj00, mpMul (hx, hx)), mpMul (adj11, mpMul (hy, hy))),
                          mpMul (adj22, mpMul (hz, hz))),
                   mpMul (twoP, mpAdd (mpAdd (mpMul (adj01, mpMul (hx, hy)), mpMul (adj02, mpMul (hx, hz))),
                                       mpMul (adj12, mpMul (hy, hz)))))
          val thetaMp = MPoly.neg r quadForm
          val ptVec = Vector.fromList [x, y, z]
          val thetaVal = MPoly.eval r (thetaMp, ptVec)
          val tx = MPoly.eval r (MPoly.deriv r (thetaMp, 0), ptVec)
          val ty = MPoly.eval r (MPoly.deriv r (thetaMp, 1), ptVec)
          val tz = MPoly.eval r (MPoly.deriv r (thetaMp, 2), ptVec)
          val (fx, fy, fz) = gradDeg3 (ctx, d3, x, y, z)
          val (ghx, ghy, ghz) = gradDeg3 (ctx, hCub, x, y, z)
          val jMat = Vector.fromList [
            Vector.fromList [fx, fy, fz],
            Vector.fromList [ghx, ghy, ghz],
            Vector.fromList [tx, ty, tz]]
          val jVal = det3 (ctx, jMat)
          val h2 = mul (hVal, hVal)
          val h3 = mul (h2, hVal)
          val xE = divF (mul (fromI (IntInf.fromInt 36), thetaVal), h2)
          val yE = divF (mul (fromI (IntInf.fromInt ~12), jVal), h3)
          val _ = (add, sub, neg, hTens, mpR)
        in
          Ell.Affine (xE, yE)
        end
    end

  fun nCoveringDeg4 (ctx : 'a RingCtx.field_ctx, d4 as {m1, m2} : 'a deg4, pt : 'a vector) : 'a Ell.point =
    let
      val r = #ring ctx
      val neg = #neg r
      val mul = #mul r
      val divF = #divF ctx
      val fromI = #fromInt r
      val () =
        if not (#isZero r (quadEval (ctx, m1, pt))) orelse not (#isZero r (quadEval (ctx, m2, pt))) then
          MathError.raiseError (MathError.Domain, "Genus1Model.nCovering", "point does not lie on quadric intersection")
        else ()
      val {m1 = t1, m2 = t2} = hessianDeg4 (ctx, d4)
      val g2 = pencilQuartic ctx d4
      val uVal = neg (quadEval (ctx, t2, pt))
      val vVal = quadEval (ctx, t1, pt)
      val c2 = fromI twoI
      fun gradQ m = Vector.map (fn x => mul (c2, x)) (matVec (ctx, m, pt))
      val jMat = Vector.fromList [gradQ m1, gradQ m2, gradQ t1, gradQ t2]
      val jVal = det4 (ctx, jMat)
      val wVal = divF (jVal, fromI (IntInf.fromInt 8))
    in
      if #isZero r uVal andalso #isZero r vVal then Ell.Inf
      else nCoveringDeg2 (ctx, g2, uVal, wVal, vVal)
    end

  fun nCovering (ctx : 'a RingCtx.field_ctx) (m : 'a model, pt : 'a vector) : 'a Ell.point =
    let val () = checkCharNot23 ("Genus1Model.nCovering", ctx) in
      case m of
        Deg2 d2 =>
          if Vector.length pt <> 3 then
            MathError.raiseError (MathError.DimensionMismatch, "Genus1Model.nCovering", "degree-2 point expects (x, y, z)")
          else nCoveringDeg2 (ctx, d2, Vector.sub (pt, 0), Vector.sub (pt, 1), Vector.sub (pt, 2))
      | Deg3 d3 =>
          if Vector.length pt <> 3 then
            MathError.raiseError (MathError.DimensionMismatch, "Genus1Model.nCovering", "degree-3 point expects (x, y, z)")
          else nCoveringDeg3 (ctx, d3, Vector.sub (pt, 0), Vector.sub (pt, 1), Vector.sub (pt, 2))
      | Deg4 d4 =>
          if Vector.length pt <> 4 then
            MathError.raiseError (MathError.DimensionMismatch, "Genus1Model.nCovering", "degree-4 point expects 4 coordinates")
          else nCoveringDeg4 (ctx, d4, pt)
      | Deg5 _ =>
          MathError.raiseError (MathError.Unsupported, "Genus1Model.nCovering", "nCovering supports degrees 2, 3, and 4")
    end

  (* ---- Cremona-Fisher-Stoll Minimization and SL_n(Z) LLL Reduction over Q ---- *)

  fun composeTransformQ (t1 : Rational.t transform, t2 : Rational.t transform) : Rational.t transform =
    let
      val r = #ring RingCtx.ratFieldCtx
      val uComp = MatCtx.mul r (#u t1, #u t2)
      val gComp =
        case (#g t1, #g t2) of
          (NONE, NONE) => NONE
        | (SOME g1, NONE) => SOME g1
        | (NONE, SOME g2) => SOME g2
        | (SOME g1, SOME g2) => SOME (MatCtx.mul r (g2, g1))
    in
      {u = uComp, g = gComp, scale = Rational.* (#scale t1, #scale t2)}
    end

  fun idTransformQ (n : int) : Rational.t transform =
    {u = idMat (RingCtx.ratFieldCtx, n), g = NONE, scale = Rational.one}

  fun ratCoeffsOfModel (m : Rational.t model) : Rational.t list =
    case m of
      Deg2 {a, b, c, d, e} => [a, b, c, d, e]
    | Deg3 {a, b, c, a2, a3, b1, b3, c1, c2, m = cm} => [a, b, c, a2, a3, b1, b3, c1, c2, cm]
    | Deg4 {m1, m2} =>
        List.concat (List.tabulate (4, fn i => List.tabulate (4, fn j => mSub (m1, i, j)))) @
        List.concat (List.tabulate (4, fn i => List.tabulate (4, fn j => mSub (m2, i, j))))
    | Deg5 {mats} =>
        List.concat (List.tabulate (5, fn k =>
          let val mk = Vector.sub (mats, k) in
            List.concat (List.tabulate (5, fn i => List.tabulate (5, fn j => mSub (mk, i, j))))
          end))

  fun isIntegralModel (m : Rational.t model) : bool =
    case m of
      Deg4 {m1, m2} =>
        (* Integral quadrics have diagonal in Z and 2*off-diagonal in Z *)
        let
          fun okM mat =
            List.all (fn i =>
              List.all (fn j =>
                let val x = mSub (mat, i, j) in
                  if i = j then Rational.isInt x
                  else Rational.isInt (Rational.* (Rational.fromInt 2, x))
                end) [0, 1, 2, 3]) [0, 1, 2, 3]
        in
          okM m1 andalso okM m2
        end
    | _ => List.all Rational.isInt (ratCoeffsOfModel m)

  fun makeIntegralQ (m : Rational.t model) : Rational.t model * Rational.t transform =
    let
      val cs = ratCoeffsOfModel m
      val n = degree m
      val lcmDen = List.foldl (fn (q, acc) => Rational.lcm (acc, Rational.den q)) oneI cs
      val gcdNum = List.foldl (fn (q, acc) =>
        Rational.gcd (acc, IntInf.* (IntInf.abs (Rational.num q), IntInf.quot (lcmDen, Rational.den q)))) zeroI cs
      val sc =
        if gcdNum = zeroI then Rational.fromIntInf lcmDen
        else
          case m of
            Deg2 _ =>
              (* Only divide out square factors of gcdNum to stay Q-equivalent for y^2 = g(x, z)! *)
              let val (_, sq) = ArithFn.core gcdNum in
                Rational.make (lcmDen, IntInf.* (sq, sq))
              end
          | _ => Rational.make (lcmDen, gcdNum)
      val tr = {u = idMat (RingCtx.ratFieldCtx, n), g = NONE, scale = sc}
    in
      (applyTransform RingCtx.ratFieldCtx (tr, m), tr)
    end

  fun discAbsQ (m : Rational.t model) : Rational.t =
    Rational.abs (#disc (cInvariantsQ m))

  fun intMatToRatSL (t : IntMat.t) : Rational.t MatCtx.mat =
    let
      val n = IntMat.rows t
      val d = IntMat.det t
      val flip = IntInf.< (d, zeroI)
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          let val v = IntMat.sub (t, i, j) in
            Rational.fromIntInf (if flip andalso i = 0 then IntInf.~ v else v)
          end))
    end

  fun l2NormModelQ (m : Rational.t model) : Rational.t =
    List.foldl (fn (q, acc) => Rational.+ (acc, Rational.* (q, q))) Rational.zero (ratCoeffsOfModel m)

  fun minimise (m0 : Rational.t model) : red_result =
    let
      val qctx = RingCtx.ratFieldCtx
      val (mInt, tr0) = makeIntegralQ m0
      val inv0 = cInvariantsQ mInt
      val dNum = IntInf.abs (Rational.num (#disc inv0))
      val candPrimes =
        if dNum <= oneI then []
        else List.map #1 (List.filter (fn (_, e) => e >= 4) (#factors (FactorInt.factorInt dNum)))

      fun tryMove (mCur, trCur, stepTr) =
        let val mNew = applyTransform qctx (stepTr, mCur) in
          if isIntegralModel mNew andalso Rational.< (discAbsQ mNew, discAbsQ mCur) then
            SOME (mNew, composeTransformQ (trCur, stepTr))
          else NONE
        end

      fun minDeg2AtP (mCur, trCur, p : IntInf.int, fuel : int) =
        if fuel <= 0 then (mCur, trCur)
        else
          case mCur of
            Deg2 {a, b, c, d, e} =>
              let
                val pQ = Rational.fromIntInf p
                val p2Inv = Rational.make (oneI, IntInf.* (p, p))
                val p4Inv = Rational.make (oneI, IntInf.pow (p, 4))
                (* Check overall p^2 content *)
                val trContent = {u = idMat (qctx, 2), g = NONE, scale = p2Inv}
              in
                case tryMove (mCur, trCur, trContent) of
                  SOME (m1, tr1) => minDeg2AtP (m1, tr1, p, fuel - 1)
                | NONE =>
                    let
                      val polyZ = IntPoly.fromCoeffs (Vector.fromList [
                        Rational.num e, Rational.num d, Rational.num c, Rational.num b, Rational.num a])
                      val roots = PolyCtx.rootsModPrime (p, polyZ)
                      (* Try moving root r to 0 (or infinity) and scaling x -> p*x with scale 1/p^2 or 1/p^4 *)
                      fun makeRootTr (isInf, rInt, sc) =
                        let
                          val uMat =
                            if isInf then
                              Vector.fromList [Vector.fromList [Rational.zero, Rational.one],
                                               Vector.fromList [pQ, Rational.zero]]
                            else
                              Vector.fromList [Vector.fromList [pQ, Rational.fromIntInf rInt],
                                               Vector.fromList [Rational.zero, Rational.one]]
                        in
                          {u = uMat, g = NONE, scale = sc}
                        end
                      val cands =
                        [makeRootTr (true, zeroI, p4Inv), makeRootTr (true, zeroI, p2Inv)] @
                        List.concat (List.map (fn rt =>
                          [makeRootTr (false, rt, p4Inv), makeRootTr (false, rt, p2Inv)]) roots)
                      fun tryCands [] = (mCur, trCur)
                        | tryCands (cTr :: rest) =
                            (case tryMove (mCur, trCur, cTr) of
                               SOME (m1, tr1) => minDeg2AtP (m1, tr1, p, fuel - 1)
                             | NONE => tryCands rest)
                    in
                      tryCands cands
                    end
              end
          | _ => (mCur, trCur)

      fun minDeg3AtP (mCur, trCur, p : IntInf.int, fuel : int) =
        if fuel <= 0 then (mCur, trCur)
        else
          let
            val pQ = Rational.fromIntInf p
            val invP = Rational.make (oneI, p)
            val invP2 = Rational.make (oneI, IntInf.* (p, p))
            val invP3 = Rational.make (oneI, IntInf.pow (p, 3))
            fun diagU (e0, e1, e2) =
              Vector.fromList [
                Vector.fromList [if e0 > 0 then pQ else Rational.one, Rational.zero, Rational.zero],
                Vector.fromList [Rational.zero, if e1 > 0 then pQ else Rational.one, Rational.zero],
                Vector.fromList [Rational.zero, Rational.zero, if e2 > 0 then pQ else Rational.one]]
            val cands = [
              {u = idMat (qctx, 3), g = NONE, scale = invP},
              {u = diagU (1, 0, 0), g = NONE, scale = invP2},
              {u = diagU (0, 1, 0), g = NONE, scale = invP2},
              {u = diagU (0, 0, 1), g = NONE, scale = invP2},
              {u = diagU (1, 1, 0), g = NONE, scale = invP3},
              {u = diagU (1, 0, 1), g = NONE, scale = invP3},
              {u = diagU (0, 1, 1), g = NONE, scale = invP3}]
            fun tryCands [] = (mCur, trCur)
              | tryCands (cTr :: rest) =
                  (case tryMove (mCur, trCur, cTr) of
                     SOME (m1, tr1) => minDeg3AtP (m1, tr1, p, fuel - 1)
                   | NONE => tryCands rest)
          in
            tryCands cands
          end

      fun minDeg4AtP (mCur, trCur, p : IntInf.int, fuel : int) =
        if fuel <= 0 then (mCur, trCur)
        else
          case mCur of
            Deg4 {m1, m2} =>
              let
                val invP = Rational.make (oneI, p)
                val pQ = Rational.fromIntInf p
                (* Check if Q1, Q2 are linearly dependent mod p *)
                fun toRow10 mat =
                  Vector.fromList [
                    Rational.num (mSub (mat, 0, 0)), Rational.num (mSub (mat, 1, 1)),
                    Rational.num (mSub (mat, 2, 2)), Rational.num (mSub (mat, 3, 3)),
                    Rational.num (Rational.* (Rational.fromInt 2, mSub (mat, 0, 1))),
                    Rational.num (Rational.* (Rational.fromInt 2, mSub (mat, 0, 2))),
                    Rational.num (Rational.* (Rational.fromInt 2, mSub (mat, 0, 3))),
                    Rational.num (Rational.* (Rational.fromInt 2, mSub (mat, 1, 2))),
                    Rational.num (Rational.* (Rational.fromInt 2, mSub (mat, 1, 3))),
                    Rational.num (Rational.* (Rational.fromInt 2, mSub (mat, 2, 3)))]
                val mat2x10 = IntMat.fromRows (Vector.fromList [toRow10 m1, toRow10 m2])
                val kerP = MatCtx.kerMod (mat2x10, p)
                val depMoves =
                  if IntMat.rows kerP > 0 then
                    let
                      val a0 = IntInf.mod (IntMat.sub (kerP, 0, 0), p)
                      val a1 = IntInf.mod (IntMat.sub (kerP, 0, 1), p)
                    in
                      if a0 <> zeroI then
                        let
                          val gM = Vector.fromList [
                            Vector.fromList [Rational.make (a0, p), Rational.make (a1, p)],
                            Vector.fromList [Rational.zero, Rational.one]]
                        in
                          [{u = idMat (qctx, 4), g = SOME gM, scale = Rational.one}]
                        end
                      else if a1 <> zeroI then
                        let
                          val gM = Vector.fromList [
                            Vector.fromList [Rational.one, Rational.zero],
                            Vector.fromList [Rational.zero, invP]]
                        in
                          [{u = idMat (qctx, 4), g = SOME gM, scale = Rational.one}]
                        end
                      else []
                    end
                  else []
                val diagMoves = List.tabulate (4, fn k =>
                  let
                    val uM = Vector.tabulate (4, fn i =>
                      Vector.tabulate (4, fn j =>
                        if i = j then (if i = k then pQ else Rational.one) else Rational.zero))
                  in
                    {u = uM, g = NONE, scale = invP}
                  end)
                fun tryCands [] = (mCur, trCur)
                  | tryCands (cTr :: rest) =
                      (case tryMove (mCur, trCur, cTr) of
                         SOME (m1', tr1') => minDeg4AtP (m1', tr1', p, fuel - 1)
                       | NONE => tryCands rest)
              in
                tryCands (depMoves @ diagMoves)
              end
          | _ => (mCur, trCur)

      val (mFinal, trFinal) = List.foldl (fn (p, (mc, tc)) =>
        case mc of
          Deg2 _ => minDeg2AtP (mc, tc, p, 12)
        | Deg3 _ => minDeg3AtP (mc, tc, p, 12)
        | Deg4 _ => minDeg4AtP (mc, tc, p, 12)
        | Deg5 _ => (mc, tc)) (mInt, tr0) candPrimes
    in
      {model = mFinal, transform = trFinal, invariants = cInvariantsQ mFinal}
    end

  (* Build symmetric integer positive-definite Gram contraction G(F) for iterative Stoll-Cremona LLL reduction *)
  fun modelGramQ (m : Rational.t model) : IntMat.t =
    let
      val qctx = RingCtx.ratFieldCtx
      fun ratGramToInt (rows : Rational.t vector vector) : IntMat.t =
        let
          val rm = RatMat.fromRows rows
          val (im, _) = RatMat.clearDenom rm
          (* Ensure strict positive definiteness by adding identity if needed *)
          val n = IntMat.rows im
        in
          if IntMat.det im = zeroI then IntMat.add (im, IntMat.identity n) else im
        end
    in
      case m of
        Deg2 {a, b, c, d, e} =>
          let
            val f0 = a
            val f1 = Rational./ (b, Rational.fromInt 4)
            val f2 = Rational./ (c, Rational.fromInt 6)
            val f3 = Rational./ (d, Rational.fromInt 4)
            val f4 = e
            fun fAt (i, j, k, l) =
              case i + j + k + l of
                0 => f0 | 1 => f1 | 2 => f2 | 3 => f3 | _ => f4
            fun entry (p, q) =
              let
                fun sumAll (j, k, l, acc) =
                  if j >= 2 then acc
                  else if k >= 2 then sumAll (j + 1, 0, 0, acc)
                  else if l >= 2 then sumAll (j, k + 1, 0, acc)
                  else sumAll (j, k, l + 1, Rational.+ (acc, Rational.* (fAt (p, j, k, l), fAt (q, j, k, l))))
              in
                sumAll (0, 0, 0, Rational.zero)
              end
          in
            ratGramToInt (Vector.tabulate (2, fn i => Vector.tabulate (2, fn j => entry (i, j))))
          end
      | Deg3 d3 =>
          let
            val f = deg3ToTensor (qctx, d3)
            fun entry (p, q) =
              let
                fun sumAll (j, k, acc) =
                  if j >= 3 then acc
                  else if k >= 3 then sumAll (j + 1, 0, acc)
                  else sumAll (j, k + 1, Rational.+ (acc, Rational.* (t3Sub (f, p, j, k), t3Sub (f, q, j, k))))
              in
                sumAll (0, 0, Rational.zero)
              end
          in
            ratGramToInt (Vector.tabulate (3, fn i => Vector.tabulate (3, fn j => entry (i, j))))
          end
      | Deg4 {m1, m2} =>
          let
            val r = #ring qctx
            val s = MatCtx.add r (MatCtx.mul r (m1, m1), MatCtx.mul r (m2, m2))
          in
            ratGramToInt s
          end
      | Deg5 {mats} =>
          let
            fun entry (p, q) =
              let
                val mp = Vector.sub (mats, p)
                val mq = Vector.sub (mats, q)
                fun sumAll (i, j, acc) =
                  if i >= 5 then acc
                  else if j >= 5 then sumAll (i + 1, 0, acc)
                  else sumAll (i, j + 1, Rational.+ (acc, Rational.* (mSub (mp, i, j), mSub (mq, i, j))))
              in
                sumAll (0, 0, Rational.zero)
              end
          in
            ratGramToInt (Vector.tabulate (5, fn i => Vector.tabulate (5, fn j => entry (i, j))))
          end
    end

  fun reduce (m0 : Rational.t model) : red_result =
    let
      val qctx = RingCtx.ratFieldCtx
      val n = degree m0
      val _ = cInvariantsQ m0
      val delta99 = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)

      fun lllIter (mCur, trCur, iter) =
        if iter >= 10 then (mCur, trCur)
        else
          let
            val gMat = modelGramQ mCur
            val tInt = Lattice.lllGram {delta = delta99} gMat
            val uStep = MatCtx.transpose (intMatToRatSL tInt)
            val trStep = {u = uStep, g = NONE, scale = Rational.one}
            val mNew = applyTransform qctx (trStep, mCur)
            val normOld = l2NormModelQ mCur
            val normNew = l2NormModelQ mNew
          in
            if Rational.< (normNew, normOld) then
              lllIter (mNew, composeTransformQ (trCur, trStep), iter + 1)
            else
              (* For degree 4, also try reducing the 2x2 pencil basis (Q1, Q2) via LLL *)
              case mCur of
                Deg4 {m1, m2} =>
                  let
                    fun dot4 (x, y) =
                      let
                        fun go (i, j, acc) =
                          if i >= 4 then acc
                          else if j >= 4 then go (i + 1, 0, acc)
                          else go (i, j + 1, Rational.+ (acc, Rational.* (mSub (x, i, j), mSub (y, i, j))))
                      in
                        go (0, 0, Rational.zero)
                      end
                    val g2R = RatMat.fromRows (Vector.fromList [
                      Vector.fromList [dot4 (m1, m1), dot4 (m1, m2)],
                      Vector.fromList [dot4 (m1, m2), dot4 (m2, m2)]])
                    val (g2I, _) = RatMat.clearDenom g2R
                  in
                    if IntMat.det g2I = zeroI then (mCur, trCur)
                    else
                      let
                        val t2 = Lattice.lllGram {delta = delta99} g2I
                        val gStep = intMatToRatSL t2
                        val trG = {u = idMat (qctx, 4), g = SOME gStep, scale = Rational.one}
                        val mG = applyTransform qctx (trG, mCur)
                      in
                        if Rational.< (l2NormModelQ mG, normOld) then
                          lllIter (mG, composeTransformQ (trCur, trG), iter + 1)
                        else (mCur, trCur)
                      end
                  end
              | Deg5 {mats} =>
                  let
                    val r = #ring qctx
                    fun matGram () =
                      let
                        val sumSq = Vector.foldl (fn (mk, acc) =>
                          MatCtx.add r (acc, MatCtx.mul r (MatCtx.transpose mk, mk))) (
                            Vector.tabulate (5, fn _ => Vector.tabulate (5, fn _ => Rational.zero))) mats
                        val (im, _) = RatMat.clearDenom (RatMat.fromRows sumSq)
                      in
                        if IntMat.det im = zeroI then IntMat.add (im, IntMat.identity 5) else im
                      end
                    val tG = Lattice.lllGram {delta = delta99} (matGram ())
                    val gStep = intMatToRatSL tG
                    val trG = {u = idMat (qctx, 5), g = SOME gStep, scale = Rational.one}
                    val mG = applyTransform qctx (trG, mCur)
                  in
                    if Rational.< (l2NormModelQ mG, normOld) then
                      lllIter (mG, composeTransformQ (trCur, trG), iter + 1)
                    else (mCur, trCur)
                  end
              | _ => (mCur, trCur)
          end

      (* Local SL_n(Z) shear polish: try elementary shears E_{ij}(+/-1) minimizing l2Norm *)
      fun shearPolish (mCur, trCur, pass) =
        if pass >= 12 then (mCur, trCur)
        else
          let
            fun makeShear (i0, j0, s) =
              Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j =>
                  if i = j then Rational.one
                  else if i = i0 andalso j = j0 then Rational.fromInt s
                  else Rational.zero))
            val curNorm = l2NormModelQ mCur
            fun tryAll (i, j, s, best) =
              if i >= n then best
              else if j >= n then tryAll (i + 1, 0, ~1, best)
              else if i = j then tryAll (i, j + 1, ~1, best)
              else if s > 1 then tryAll (i, j + 1, ~1, best)
              else if s = 0 then tryAll (i, j, 1, best)
              else
                let
                  val trS = {u = makeShear (i, j, s), g = NONE, scale = Rational.one}
                  val mS = applyTransform qctx (trS, mCur)
                  val nS = l2NormModelQ mS
                  val best' =
                    case best of
                      NONE => if Rational.< (nS, curNorm) then SOME (nS, mS, trS) else NONE
                    | SOME (bn, _, _) => if Rational.< (nS, bn) then SOME (nS, mS, trS) else best
                in
                  tryAll (i, j, s + 2, best')
                end
          in
            case tryAll (0, 0, ~1, NONE) of
              NONE => (mCur, trCur)
            | SOME (_, mBest, trBest) => shearPolish (mBest, composeTransformQ (trCur, trBest), pass + 1)
          end

      val (m1, tr1) = lllIter (m0, idTransformQ n, 0)
      val (m2, tr2) = shearPolish (m1, tr1, 0)
    in
      {model = m2, transform = tr2, invariants = cInvariantsQ m2}
    end

  fun minimiseAndReduce (m0 : Rational.t model) : red_result =
    let
      val r1 = minimise m0
      val r2 = reduce (#model r1)
    in
      {model = #model r2,
       transform = composeTransformQ (#transform r1, #transform r2),
       invariants = #invariants r2}
    end
end
