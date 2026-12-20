(* Elliptic curves over `Q`, number fields `K`, finite fields `F_q`, and generic
   `RingCtx.field_ctx` domains: Weierstrass group law, Tate local/global
   reduction, minimal models, torsion, Weil & Tate pairings, Velu isogenies,
   CM / supersingularity, and Schoof-Elkies-Atkin (SEA) point counting.

   Implements: ELL *)

structure Ell :> ELL =
struct
  (* ---- Public Types ---- *)

  type 'a weierstrass = {a1 : 'a, a2 : 'a, a3 : 'a, a4 : 'a, a6 : 'a}

  datatype 'a point =
      Inf
    | Affine of 'a * 'a

  type 'a change = {u : 'a, r : 'a, s : 'a, t : 'a}

  type local_red = {
    condExp : int,
    kodairaCode : string,
    change : Rational.t change,
    tamagawa : int
  }

  type global_red = {
    conductor : IntInf.int,
    change : Rational.t change,
    tamagawaProd : IntInf.int,
    localReds : (IntInf.int * local_red) list
  }

  type 'a isogeny_map = {
    degree : int,
    target : 'a weierstrass,
    mapX : 'a RatFunc.rfrac,
    mapY : 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly * 'a PolyCtx.poly
  }

  type curve_q = {
    model : Rational.t weierstrass,
    b2 : Rational.t,
    b4 : Rational.t,
    b6 : Rational.t,
    b8 : Rational.t,
    c4 : Rational.t,
    c6 : Rational.t,
    disc : Rational.t,
    j : Rational.t,
    prec : int
  }

  type curve_nf = {
    nf : Nf.t,
    ctx : Nf.elt RingCtx.field_ctx,
    model : Nf.elt weierstrass,
    b2 : Nf.elt,
    b4 : Nf.elt,
    b6 : Nf.elt,
    b8 : Nf.elt,
    c4 : Nf.elt,
    c6 : Nf.elt,
    disc : Nf.elt,
    j : Nf.elt
  }

  type curve_ff = {
    ff : FiniteField.field,
    ctx : FiniteField.elt RingCtx.field_ctx,
    fctx : FiniteField.elt RingCtx.finite_field_ctx,
    model : FiniteField.elt weierstrass,
    b2 : FiniteField.elt,
    b4 : FiniteField.elt,
    b6 : FiniteField.elt,
    b8 : FiniteField.elt,
    c4 : FiniteField.elt,
    c6 : FiniteField.elt,
    disc : FiniteField.elt,
    j : FiniteField.elt
  }

  (* ---- Scalar & Modular Helpers ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val sixI : IntInf.int = IntInf.fromInt 6
  val sevenI : IntInf.int = IntInf.fromInt 7
  val eightI : IntInf.int = IntInf.fromInt 8
  val nineI : IntInf.int = IntInf.fromInt 9
  val twelveI : IntInf.int = IntInf.fromInt 12
  val twentyFourI : IntInf.int = IntInf.fromInt 24
  val thirtySixI : IntInf.int = IntInf.fromInt 36

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = IntInf.rem (a, m)
    in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun powInfLarge (b : IntInf.int, e : IntInf.int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if IntInf.<= (k, zeroI) then acc
        else
          let
            val (q, r) = IntInf.quotRem (k, twoI)
            val acc' = if r <> zeroI then IntInf.* (acc, base) else acc
          in
            if q = zeroI then acc' else go (IntInf.* (base, base), q, acc')
          end
    in
      go (b, e, oneI)
    end

  fun powModInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if IntInf.<= (k, zeroI) then acc
        else
          let
            val (q, r) = IntInf.quotRem (k, twoI)
            val acc' = if r <> zeroI then modPos (IntInf.* (acc, base), m) else acc
          in
            if q = zeroI then acc' else go (modPos (IntInf.* (base, base), m), q, acc')
          end
    in
      if m = oneI then zeroI else go (modPos (b, m), e, oneI)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int)
        : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} =
        go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun invModP (oper : string, a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val x = modPos (a, p)
    in
      if x = zeroI then
        MathError.raiseError (MathError.DivByZero, oper, "division by zero modulo prime")
      else
        let
          val {g, u, ...} = extGcdInf (x, p)
        in
          if g <> oneI then
            MathError.raiseError (MathError.DivByZero, oper, "non-invertible element modulo prime")
          else
            modPos (u, p)
        end
    end

  fun crtPair (a1 : IntInf.int, m1 : IntInf.int, a2 : IntInf.int, m2 : IntInf.int)
        : (IntInf.int * IntInf.int) option =
    let
      val {g, u, ...} = extGcdInf (m1, m2)
      val diff = IntInf.- (a2, a1)
      val (q, r) = IntInf.quotRem (diff, g)
    in
      if r <> zeroI then NONE
      else
        let
          val m2' = IntInf.quot (m2, g)
          val k = modPos (IntInf.* (q, u), m2')
          val lcmM = IntInf.* (m1, m2')
          val res = modPos (IntInf.+ (a1, IntInf.* (m1, k)), lcmM)
        in
          SOME (res, lcmM)
        end
    end

  fun valRat (x : Rational.t, p : IntInf.int) : int option =
    if Rational.isZero x then NONE
    else
      let
        val vn = case MathBits.valuation (Rational.num x, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (Rational.den x, p) of SOME (v, _) => v | NONE => 0
      in
        SOME (vn - vd)
      end

  fun ratModP (oper : string, x : Rational.t, p : IntInf.int) : IntInf.int =
    let
      val n = modPos (Rational.num x, p)
      val d = modPos (Rational.den x, p)
    in
      if d = zeroI then
        MathError.raiseError (MathError.DivByZero, oper, "non-p-integral rational")
      else if d = oneI then n
      else modPos (IntInf.* (n, invModP (oper, d, p)), p)
    end

  fun ratDivP (x : Rational.t, p : IntInf.int, k : int) : Rational.t =
    if k = 0 then x
    else if k > 0 then Rational./ (x, Rational.fromIntInf (powInf (p, k)))
    else Rational.* (x, Rational.fromIntInf (powInf (p, ~k)))

  fun sqrtModP (a : IntInf.int, p : IntInf.int) : IntInf.int option =
    let
      val a0 = modPos (a, p)
    in
      if a0 = zeroI then SOME zeroI
      else if p = twoI then SOME a0
      else if ArithFn.kronecker (a0, p) <> 1 then NONE
      else if IntInf.rem (p, fourI) = threeI then
        SOME (powModInf (a0, IntInf.quot (IntInf.+ (p, oneI), fourI), p))
      else
        let
          fun factor2 (m, s) =
            let
              val (q, r) = IntInf.quotRem (m, twoI)
            in
              if r = zeroI then factor2 (q, s + 1) else (m, s)
            end
          val (q, s) = factor2 (IntInf.- (p, oneI), 0)
          fun findZ z =
            if ArithFn.kronecker (z, p) = ~1 then z
            else findZ (IntInf.+ (z, oneI))
          val z = findZ twoI
          fun loop (m, c, t, r) =
            if t = oneI then SOME r
            else
              let
                fun findI (i, tt) =
                  if i >= m then m
                  else if tt = oneI then i
                  else findI (i + 1, modPos (IntInf.* (tt, tt), p))
                val i = findI (1, modPos (IntInf.* (t, t), p))
                fun sqK (v, k) =
                  if k <= 0 then v else sqK (modPos (IntInf.* (v, v), p), k - 1)
                val b = sqK (c, m - i - 1)
                val b2 = modPos (IntInf.* (b, b), p)
              in
                loop (i, b2, modPos (IntInf.* (t, b2), p), modPos (IntInf.* (r, b), p))
              end
        in
          loop (s, powModInf (z, q, p), powModInf (a0, q, p),
                powModInf (a0, IntInf.quot (IntInf.+ (q, oneI), twoI), p))
        end
    end

  fun sortUniqueInts (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            if x < y then x :: y :: ys
            else if x = y then y :: ys
            else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun sortUniqueInf (xs : IntInf.int list) : IntInf.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) =
            if IntInf.< (x, y) then x :: y :: ys
            else if x = y then y :: ys
            else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  (* ---- Section 1: Generic Curve Arithmetic over any FieldCtx ---- *)

  fun invariantsCtx (ctx : 'a RingCtx.field_ctx) (w : 'a weierstrass) =
    let
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val neg = #neg r
      val mul = #mul r
      val fromI = #fromInt r
      val divF = #divF ctx
      val {a1, a2, a3, a4, a6} = w
      val c2 = fromI twoI
      val c3 = fromI threeI
      val c4k = fromI fourI
      val c8 = fromI eightI
      val c9 = fromI nineI
      val c24 = fromI twentyFourI
      val c27 = fromI (IntInf.fromInt 27)
      val c36 = fromI thirtySixI
      val c216 = fromI (IntInf.fromInt 216)

      val a1_2 = mul (a1, a1)
      val a3_2 = mul (a3, a3)
      val a4_2 = mul (a4, a4)
      val a1a3 = mul (a1, a3)

      val b2 = add (a1_2, mul (c4k, a2))
      val b4 = add (mul (c2, a4), a1a3)
      val b6 = add (a3_2, mul (c4k, a6))
      val b8 =
        sub (add (add (mul (a1_2, a6), mul (c4k, mul (a2, a6))),
                  mul (a2, a3_2)),
             add (mul (a1a3, a4), a4_2))

      val b2_2 = mul (b2, b2)
      val b2_3 = mul (b2_2, b2)
      val b4_2 = mul (b4, b4)
      val b4_3 = mul (b4_2, b4)
      val b6_2 = mul (b6, b6)

      val c4 = sub (b2_2, mul (c24, b4))
      val c6 =
        sub (add (neg b2_3, mul (c36, mul (b2, b4))),
             mul (c216, b6))
      val disc =
        add (sub (sub (neg (mul (b2_2, b8)), mul (c8, b4_3)),
                  mul (c27, b6_2)),
             mul (c9, mul (b2, mul (b4, b6))))
    in
      if #isZero r disc then
        MathError.raiseError (MathError.Singular, "Ell.invariantsCtx", "singular Weierstrass model")
      else
        let
          val c4_3 = mul (mul (c4, c4), c4)
          val j = divF (c4_3, disc)
        in
          {b2 = b2, b4 = b4, b6 = b6, b8 = b8, c4 = c4, c6 = c6, disc = disc, j = j}
        end
    end

  fun fromJCtx (ctx : 'a RingCtx.field_ctx) (j : 'a) : 'a weierstrass =
    let
      val r = #ring ctx
      val zero = #zero r
      val one = #one r
      val isZero = #isZero r
      val equal = #equal r
      val sub = #sub r
      val fromI = #fromInt r
      val divF = #divF ctx
    in
      if isZero j then
        if isZero (fromI threeI) then
          {a1 = zero, a2 = zero, a3 = zero, a4 = one, a6 = zero}
        else
          {a1 = zero, a2 = zero, a3 = one, a4 = zero, a6 = zero}
      else if equal (j, fromI (IntInf.fromInt 1728)) then
        {a1 = zero, a2 = zero, a3 = zero, a4 = one, a6 = zero}
      else
        let
          val k = sub (j, fromI (IntInf.fromInt 1728))
          val a4 = divF (fromI (IntInf.fromInt (~36)), k)
          val a6 = divF (fromI (IntInf.fromInt (~1)), k)
        in
          {a1 = one, a2 = zero, a3 = zero, a4 = a4, a6 = a6}
        end
    end

  fun isOnCurveCtx (ctx : 'a RingCtx.field_ctx) (w : 'a weierstrass, p : 'a point) : bool =
    case p of
      Inf => true
    | Affine (x, y) =>
        let
          val r = #ring ctx
          val add = #add r
          val mul = #mul r
          val {a1, a2, a3, a4, a6} = w
          val lhs = add (mul (y, y), mul (y, add (mul (a1, x), a3)))
          val x2 = mul (x, x)
          val x3 = mul (x2, x)
          val rhs = add (add (x3, mul (a2, x2)), add (mul (a4, x), a6))
        in
          #equal r (lhs, rhs)
        end

  fun negCtx (ctx : 'a RingCtx.field_ctx) (w : 'a weierstrass, p : 'a point) : 'a point =
    case p of
      Inf => Inf
    | Affine (x, y) =>
        let
          val r = #ring ctx
          val {a1, a3, ...} = w
        in
          Affine (x, #neg r (#add r (y, #add r (#mul r (a1, x), a3))))
        end

  fun addCtx (ctx : 'a RingCtx.field_ctx)
        (w : 'a weierstrass, p : 'a point, q : 'a point) : 'a point =
    case (p, q) of
      (Inf, _) => q
    | (_, Inf) => p
    | (Affine (x1, y1), Affine (x2, y2)) =>
        let
          val r = #ring ctx
          val add = #add r
          val sub = #sub r
          val mul = #mul r
          val equal = #equal r
          val isZero = #isZero r
          val fromI = #fromInt r
          val divF = #divF ctx
          val {a1, a2, a3, a4, ...} = w
        in
          if equal (x1, x2) then
            let
              val den = add (y1, add (y2, add (mul (a1, x1), a3)))
            in
              if isZero den then Inf
              else
                let
                  val x1_2 = mul (x1, x1)
                  val num =
                    sub (add (mul (fromI threeI, x1_2),
                              add (mul (fromI twoI, mul (a2, x1)), a4)),
                         mul (a1, y1))
                  val lam = divF (num, den)
                  val x3 = sub (sub (add (mul (lam, lam), mul (a1, lam)), a2), add (x1, x2))
                  val y3 = sub (sub (mul (lam, sub (x1, x3)), y1), add (mul (a1, x3), a3))
                in
                  Affine (x3, y3)
                end
            end
          else
            let
              val lam = divF (sub (y2, y1), sub (x2, x1))
              val x3 = sub (sub (add (mul (lam, lam), mul (a1, lam)), a2), add (x1, x2))
              val y3 = sub (sub (mul (lam, sub (x1, x3)), y1), add (mul (a1, x3), a3))
            in
              Affine (x3, y3)
            end
        end

  fun subCtx (ctx : 'a RingCtx.field_ctx)
        (w : 'a weierstrass, p : 'a point, q : 'a point) : 'a point =
    addCtx ctx (w, p, negCtx ctx (w, q))

  fun mulCtx (ctx : 'a RingCtx.field_ctx)
        (w : 'a weierstrass, p : 'a point, n : IntInf.int) : 'a point =
    if n = zeroI then Inf
    else
      let
        val (base, k) =
          if IntInf.< (n, zeroI) then (negCtx ctx (w, p), IntInf.~ n) else (p, n)
        fun go (cur, m, acc) =
          if m = zeroI then acc
          else
            let
              val (q, rem) = IntInf.quotRem (m, twoI)
              val acc' = if rem <> zeroI then addCtx ctx (w, acc, cur) else acc
            in
              if q = zeroI then acc'
              else go (addCtx ctx (w, cur, cur), q, acc')
            end
      in
        case base of
          Inf => Inf
        | _ => go (base, k, Inf)
      end

  fun changeCurveCtx (ctx : 'a RingCtx.field_ctx)
        (w : 'a weierstrass, ch : 'a change) : 'a weierstrass =
    let
      val ring = #ring ctx
      val add = #add ring
      val sub = #sub ring
      val mul = #mul ring
      val fromI = #fromInt ring
      val divF = #divF ctx
      val {a1, a2, a3, a4, a6} = w
      val {u, r = cr, s, t} = ch
    in
      if #isZero ring u then
        MathError.raiseError (MathError.Domain, "Ell.changeCurveCtx", "coordinate change unit u cannot be zero")
      else
        let
          val u2 = mul (u, u)
          val u3 = mul (u2, u)
          val u4 = mul (u2, u2)
          val u6 = mul (u3, u3)
          val c2 = fromI twoI
          val c3 = fromI threeI
          val r2 = mul (cr, cr)
          val r3 = mul (r2, cr)
          val s2 = mul (s, s)
          val t2 = mul (t, t)
          val a1' = divF (add (a1, mul (c2, s)), u)
          val a2' = divF (sub (add (sub (a2, mul (s, a1)), mul (c3, cr)), s2), u2)
          val a3' = divF (add (add (a3, mul (cr, a1)), mul (c2, t)), u3)
          val a4' =
            divF (sub (add (sub (add (sub (a4, mul (s, a3)),
                                      mul (c2, mul (cr, a2))),
                                 mul (add (t, mul (cr, s)), a1)),
                            mul (c3, r2)),
                       mul (c2, mul (s, t))),
                  u4)
          val a6' =
            divF (sub (sub (sub (add (add (add (a6, mul (cr, a4)), mul (r2, a2)), r3),
                                 mul (t, a3)),
                            t2),
                       mul (cr, mul (t, a1))),
                  u6)
        in
          {a1 = a1', a2 = a2', a3 = a3', a4 = a4', a6 = a6'}
        end
    end

  fun changePointCtx (ctx : 'a RingCtx.field_ctx) (p : 'a point, ch : 'a change) : 'a point =
    case p of
      Inf => Inf
    | Affine (x, y) =>
        let
          val ring = #ring ctx
          val sub = #sub ring
          val mul = #mul ring
          val divF = #divF ctx
          val {u, r = cr, s, t} = ch
        in
          if #isZero ring u then
            MathError.raiseError (MathError.Domain, "Ell.changePointCtx", "u cannot be zero")
          else
            let
              val u2 = mul (u, u)
              val u3 = mul (u2, u)
              val dx = sub (x, cr)
              val x' = divF (dx, u2)
              val y' = divF (sub (sub (y, mul (s, dx)), t), u3)
            in
              Affine (x', y')
            end
        end

  fun changePointInvCtx (ctx : 'a RingCtx.field_ctx) (p : 'a point, ch : 'a change) : 'a point =
    case p of
      Inf => Inf
    | Affine (x', y') =>
        let
          val ring = #ring ctx
          val add = #add ring
          val mul = #mul ring
          val {u, r = cr, s, t} = ch
          val u2 = mul (u, u)
          val u3 = mul (u2, u)
          val u2x = mul (u2, x')
        in
          Affine (add (u2x, cr), add (add (mul (u3, y'), mul (s, u2x)), t))
        end

  fun changeComposeCtx (ctx : 'a RingCtx.field_ctx) (c1 : 'a change, c2 : 'a change) : 'a change =
    let
      val ring = #ring ctx
      val add = #add ring
      val mul = #mul ring
      val {u = u1, r = r1, s = s1, t = t1} = c1
      val {u = u2, r = r2, s = s2, t = t2} = c2
      val u1_2 = mul (u1, u1)
      val u1_3 = mul (u1_2, u1)
      val u = mul (u1, u2)
      val r = add (r1, mul (u1_2, r2))
      val s = add (s1, mul (u1, s2))
      val t = add (add (t1, mul (s1, mul (u1_2, r2))), mul (u1_3, t2))
    in
      {u = u, r = r, s = s, t = t}
    end

  fun changeInvertCtx (ctx : 'a RingCtx.field_ctx) (c : 'a change) : 'a change =
    let
      val ring = #ring ctx
      val sub = #sub ring
      val neg = #neg ring
      val mul = #mul ring
      val divF = #divF ctx
      val {u, r, s, t} = c
    in
      if #isZero ring u then
        MathError.raiseError (MathError.Domain, "Ell.changeInvertCtx", "u cannot be zero")
      else
        let
          val u2 = mul (u, u)
          val u3 = mul (u2, u)
        in
          {u = #inv ctx u,
           r = divF (neg r, u2),
           s = divF (neg s, u),
           t = divF (sub (mul (s, r), t), u3)}
        end
    end

  (* Division polynomials f_n(x) where:
     - odd n: psi_n = f_n(x)
     - even n >= 2: psi_n = (2y + a1 x + a3) * f_n(x), psi_2^2 = B(x) = 4x^3 + b2 x^2 + 2 b4 x + b6
     PARI elldivpol(E, n) returns f_n(x) for odd n, and f_n(x) * B(x) for even n >= 2. *)
  fun divPolParts (ctx : 'a RingCtx.field_ctx, w : 'a weierstrass, n : int)
        : 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val r = #ring ctx
      val zero = #zero r
      val one = #one r
      val fromI = #fromInt r
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val padd = PolyCtx.add r
      val psub = PolyCtx.sub r
      val pmul = PolyCtx.mul r
      val pnorm = PolyCtx.normalize r
      fun pconst c = pnorm (Vector.fromList [c])
      val zeroP = pnorm (Vector.fromList [])
      val oneP = pconst one

      val {a1, a2, a3, a4, a6} = w
      val b2 = add (mul (a1, a1), mul (fromI fourI, a2))
      val b4 = add (mul (fromI twoI, a4), mul (a1, a3))
      val b6 = add (mul (a3, a3), mul (fromI fourI, a6))
      val b8 =
        sub (add (add (mul (mul (a1, a1), a6), mul (fromI fourI, mul (a2, a6))),
                  mul (a2, mul (a3, a3))),
             add (mul (mul (a1, a3), a4), mul (a4, a4)))

      val polyB = pnorm (Vector.fromList [b6, mul (fromI twoI, b4), b2, fromI fourI])
      val polyB2 = pmul (polyB, polyB)
      val isChar2 = #isZero r (fromI twoI)

      val f3 = pnorm (Vector.fromList
        [b8, mul (fromI threeI, b6), mul (fromI threeI, b4), b2, fromI threeI])
      val f4 = pnorm (Vector.fromList
        [sub (mul (b4, b8), mul (b6, b6)),
         sub (mul (b2, b8), mul (b4, b6)),
         mul (fromI (IntInf.fromInt 10), b8),
         mul (fromI (IntInf.fromInt 10), b6),
         mul (fromI fiveI, b4),
         b2,
         fromI twoI])

      fun phi2Of (u : 'a PolyCtx.poly, v : 'a PolyCtx.poly) : 'a PolyCtx.poly =
        (* u^4 - b4 u^2 v^2 - 2 b6 u v^3 - b8 v^4 *)
        let
          val u2 = pmul (u, u)
          val u4 = pmul (u2, u2)
          val v2 = pmul (v, v)
          val v3 = pmul (v2, v)
          val v4 = pmul (v2, v2)
          val t2 = pmul (pconst b4, pmul (u2, v2))
          val t3 = pmul (pconst (mul (fromI twoI, b6)), pmul (u, v3))
          val t4 = pmul (pconst b8, v4)
        in
          psub (psub (psub (u4, t2), t3), t4)
        end

      val inv2Opt = #invOpt r (fromI twoI)
      val xPoly = pnorm (Vector.fromList [zero, one])

      (* Memoize small array of f_0..f_n plus phi_m/psi_m^2 for char 2 if needed *)
      val tbl = Array.array (Int.max (n + 2, 5), NONE : 'a PolyCtx.poly option)
      val () = Array.update (tbl, 0, SOME zeroP)
      val () = Array.update (tbl, 1, SOME oneP)
      val () = Array.update (tbl, 2, SOME oneP)
      val () = Array.update (tbl, 3, SOME f3)
      val () = Array.update (tbl, 4, SOME f4)

      fun getF (k : int) : 'a PolyCtx.poly =
        if k < 0 then zeroP
        else
          case Array.sub (tbl, k) of
            SOME p => p
          | NONE =>
              let
                val res =
                  if k mod 2 = 1 then
                    let
                      val m = k div 2
                      val fm = getF m
                      val fm1 = getF (m + 1)
                      val fm2 = getF (m + 2)
                      val fmm1 = getF (m - 1)
                      val fm_3 = pmul (fm, pmul (fm, fm))
                      val fm1_3 = pmul (fm1, pmul (fm1, fm1))
                      val t1 = pmul (fm2, fm_3)
                      val t2 = pmul (fmm1, fm1_3)
                    in
                      if m mod 2 = 0 then psub (pmul (t1, polyB2), t2)
                      else psub (t1, pmul (t2, polyB2))
                    end
                  else
                    let
                      val m = k div 2
                    in
                      case inv2Opt of
                        SOME inv2 =>
                          let
                            val fm = getF m
                            val fm2 = getF (m + 2)
                            val fmm1 = getF (m - 1)
                            val fmm2 = getF (m - 2)
                            val fm1 = getF (m + 1)
                            val diff = psub (pmul (fm2, pmul (fmm1, fmm1)),
                                             pmul (fmm2, pmul (fm1, fm1)))
                          in
                            pmul (pconst inv2, pmul (fm, diff))
                          end
                      | NONE =>
                          (* Characteristic 2: use doubling phi_m, psi_m^2 *)
                          let
                            val fm = getF m
                            val fmm1 = getF (m - 1)
                            val fm1 = getF (m + 1)
                            val psiSqM =
                              if m mod 2 = 1 then pmul (fm, fm)
                              else pmul (pmul (fm, fm), polyB)
                            val prodAdj =
                              if m mod 2 = 1 then pmul (pmul (fmm1, fm1), polyB)
                              else pmul (fmm1, fm1)
                            val phiM = psub (pmul (xPoly, psiSqM), prodAdj)
                            val linA13 = pnorm (Vector.fromList [a3, a1])
                            val factor = padd (pmul (pconst a1, phiM), pmul (pconst a3, psiSqM))
                          in
                            if m mod 2 = 1 then
                              let
                                val (q, _) = PolyCtx.divRem ctx (pmul (pmul (fm, fm), factor), linA13)
                              in
                                q
                              end
                            else
                              pmul (pmul (pmul (fm, fm), linA13), factor)
                          end
                    end
                val () = ignore isChar2
                val () = ignore phi2Of
              in
                Array.update (tbl, k, SOME res);
                res
              end
    in
      if n < 0 then
        MathError.raiseError (MathError.Domain, "Ell.divPolCtx", "n must be >= 0")
      else
        (getF n, polyB)
    end

  fun divPolCtx (ctx : 'a RingCtx.field_ctx) (w : 'a weierstrass, n : int) : 'a PolyCtx.poly =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "Ell.divPolCtx", "n must be >= 0")
    else if n = 0 then PolyCtx.normalize (#ring ctx) (Vector.fromList [])
    else
      let
        val (fnPoly, polyB) = divPolParts (ctx, w, n)
      in
        if n mod 2 = 0 then PolyCtx.mul (#ring ctx) (fnPoly, polyB)
        else fnPoly
      end

  fun xnCtx (ctx : 'a RingCtx.field_ctx) (w : 'a weierstrass, n : int)
        : 'a PolyCtx.poly * 'a PolyCtx.poly =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "Ell.xnCtx", "n must be >= 1")
    else
      let
        val r = #ring ctx
        val pmul = PolyCtx.mul r
        val psub = PolyCtx.sub r
        val xPoly = PolyCtx.normalize r (Vector.fromList [#zero r, #one r])
        val (fnPoly, polyB) = divPolParts (ctx, w, n + 1)
        val fnCur = if n = 1 then PolyCtx.normalize r (Vector.fromList [#one r])
                    else #1 (divPolParts (ctx, w, n))
        val fnPrev = #1 (divPolParts (ctx, w, n - 1))
        val fnNext = fnPoly
        val psiSq =
          if n mod 2 = 1 then pmul (fnCur, fnCur)
          else pmul (pmul (fnCur, fnCur), polyB)
        val prodAdj =
          if n mod 2 = 1 then pmul (pmul (fnPrev, fnNext), polyB)
          else pmul (fnPrev, fnNext)
        val phiN = psub (pmul (xPoly, psiSq), prodAdj)
      in
        (phiN, psiSq)
      end

  fun isogenyCtx (ctx : 'a RingCtx.field_ctx)
        (w : 'a weierstrass, kernelPoly : 'a PolyCtx.poly) : 'a isogeny_map =
    let
      val r = #ring ctx
      val zero = #zero r
      val one = #one r
      val add = #add r
      val sub = #sub r
      val neg = #neg r
      val mul = #mul r
      val fromI = #fromInt r
      val isZero = #isZero r
      val padd = PolyCtx.add r
      val psub = PolyCtx.sub r
      val pmul = PolyCtx.mul r
      val pneg = PolyCtx.neg r
      val pderiv = PolyCtx.deriv r
      val pnorm = PolyCtx.normalize r
      fun pconst c = pnorm (Vector.fromList [c])
      val zeroP = pnorm (Vector.fromList [])
      val oneP = pconst one
      val xPoly = pnorm (Vector.fromList [zero, one])

      val degH = PolyCtx.degree kernelPoly
    in
      if degH < 0 then
        MathError.raiseError (MathError.Domain, "Ell.isogenyCtx", "kernel polynomial cannot be zero")
      else if degH = 0 then
        {degree = 1, target = w,
         mapX = RatFunc.make ctx (xPoly, oneP),
         mapY = (oneP, zeroP, zeroP, oneP)}
      else
        let
          val leadH = Vector.sub (kernelPoly, degH)
          val hMonic =
            if #equal r (leadH, one) then kernelPoly
            else pnorm (Vector.map (fn c => #divF ctx (c, leadH)) kernelPoly)
          val {a1, a2, a3, a4, a6} = w
          val b2 = add (mul (a1, a1), mul (fromI fourI, a2))
          val b4 = add (mul (fromI twoI, a4), mul (a1, a3))
          val b6 = add (mul (a3, a3), mul (fromI fourI, a6))
          val polyB = pnorm (Vector.fromList [b6, mul (fromI twoI, b4), b2, fromI fourI])
          val isChar2 = isZero (fromI twoI)

          (* T(x) = gcd(H, B) for 2-torsion factor; in char 2, B = (a1 x + a3)^2 *)
          val polyBForGcd =
            if isChar2 then pnorm (Vector.fromList [a3, a1]) else polyB
          val polyT = PolyCtx.gcd ctx (hMonic, polyBForGcd)
          val degT = PolyCtx.degree polyT
          val () =
            if degT <> 0 andalso degT <> 1 andalso degT <> 3 then
              MathError.raiseError (MathError.Domain, "Ell.isogenyCtx",
                "invalid 2-torsion factor degree in kernel polynomial")
            else ()
          val (polyQ, remQ) = PolyCtx.divRem ctx (hMonic, polyT)
          val () =
            if PolyCtx.degree remQ >= 0 then
              MathError.raiseError (MathError.Domain, "Ell.isogenyCtx", "kernel division error")
            else ()
          val degQ = PolyCtx.degree polyQ
          val degree = 2 * degH + 1 - degT

          fun polyCoeff (p, k) =
            if k < 0 orelse k >= Vector.length p then zero else Vector.sub (p, k)

          (* Power sums p1, p2, p3 of roots of monic polynomial P of degree d *)
          fun powerSums3 (p : 'a PolyCtx.poly, d : int) : 'a * 'a * 'a =
            if d <= 0 then (zero, zero, zero)
            else
              let
                val s1 = neg (polyCoeff (p, d - 1))
                val s2 = polyCoeff (p, d - 2)
                val s3 = neg (polyCoeff (p, d - 3))
                val p1 = s1
                val p2 = sub (mul (s1, s1), mul (fromI twoI, s2))
                val p3 = add (sub (mul (mul (s1, s1), s1),
                                   mul (fromI threeI, mul (s1, s2))),
                              mul (fromI threeI, s3))
              in
                (p1, p2, p3)
              end

          val (qP1, qP2, qP3) = powerSums3 (polyQ, degQ)
          val (tP1, tP2, tP3) = powerSums3 (polyT, degT)

          (* Sum of v_Q, w_Q over Q (roots of polyQ) *)
          val vQ =
            add (add (mul (fromI sixI, qP2), mul (b2, qP1)),
                 mul (fromI (IntInf.fromInt degQ), b4))
          val wQ =
            add (add (mul (fromI (IntInf.fromInt 10), qP3),
                      mul (mul (fromI twoI, b2), qP2)),
                 add (mul (mul (fromI threeI, b4), qP1),
                      mul (fromI (IntInf.fromInt degQ), b6)))

          (* Sum of v_T, w_T over T (roots of polyT) *)
          val (vT, wT, rtPoly, char2TNum0) =
            if degT = 0 then (zero, zero, zeroP, zeroP)
            else if not isChar2 then
              let
                val inv2 = #inv ctx (fromI twoI)
                val v2Poly = pnorm (Vector.fromList [mul (b4, inv2), mul (b2, inv2), fromI threeI])
                val (_, rT) = PolyCtx.divRem ctx (pmul (v2Poly, pderiv polyT), polyT)
                val vt = add (add (mul (fromI threeI, tP2),
                                   mul (mul (b2, inv2), tP1)),
                              mul (fromI (IntInf.fromInt degT), mul (b4, inv2)))
                val wt = add (add (mul (fromI threeI, tP3),
                                   mul (mul (b2, inv2), tP2)),
                              mul (mul (b4, inv2), tP1))
              in
                (vt, wt, rT, zeroP)
              end
            else
              (* Char 2, degT = 1: T(x) = x + x0, a1*x0 + a3 = 0 *)
              let
                val x0 = neg (polyCoeff (polyT, 0))
                val x0_2 = mul (x0, x0)
                val x0_3 = mul (x0_2, x0)
                val rhs = add (add (x0_3, mul (a2, x0_2)), add (mul (a4, x0), a6))
                val y0 =
                  if isZero rhs then zero
                  else
                    let
                      fun findSqrt (prev, cur, step) =
                        if #equal r (cur, rhs) then prev
                        else if step >= 4096 then
                          MathError.raiseError (MathError.Domain, "Ell.isogenyCtx",
                            "2-torsion point y-coordinate has no square root in field")
                        else findSqrt (cur, mul (cur, cur), step + 1)
                    in
                      findSqrt (rhs, mul (rhs, rhs), 1)
                    end
                val vt = add (add (x0_2, a4), mul (a1, y0))
                val wt = mul (x0, vt)
                val xMinusX0 = psub (xPoly, pconst x0)
                val tShift = pmul (pconst vt, padd (pmul (pconst a1, xMinusX0), pconst y0))
              in
                (vt, wt, pconst vt, tShift)
              end

          val vSum = add (vQ, vT)
          val wSum = add (wQ, wT)

          val a4' = sub (a4, mul (fromI fiveI, vSum))
          val a6' = sub (sub (a6, mul (b2, vSum)), mul (fromI sevenI, wSum))
          val targetW = {a1 = a1, a2 = a2, a3 = a3, a4 = a4', a6 = a6'}

          (* Rational map X(x) = N_X(x) / D_X(x) via partial fractions without factoring! *)
          val polyV = pnorm (Vector.fromList [b4, b2, fromI sixI])
          val dQ = pderiv polyQ
          val (_, rV) = if degQ > 0 then PolyCtx.divRem ctx (pmul (polyV, dQ), polyQ) else (zeroP, zeroP)
          val (_, rB) = if degQ > 0 then PolyCtx.divRem ctx (pmul (polyB, dQ), polyQ) else (zeroP, zeroP)
          val rB2Term = psub (pmul (rB, dQ), pmul (pderiv rB, polyQ))
          val polyQ2 = pmul (polyQ, polyQ)

          val numX =
            padd (padd (pmul (xPoly, pmul (polyQ2, polyT)),
                        pmul (pmul (rV, polyQ), polyT)),
                  padd (pmul (rB2Term, polyT),
                        pmul (rtPoly, polyQ2)))
          val denX = pmul (polyQ2, polyT)
          val mapX = RatFunc.make ctx (numX, denX)

          (* Rational map Y(x, y) = (num1(x)*y + num0(x)) / (0*y + den0(x)) *)
          val (yNum1, yNum0, yDen0) =
            if not isChar2 then
              (* 2*Y + a1*X + a3 = (2*y + a1*x + a3) * dX/dx *)
              let
                val inv2 = #inv ctx (fromI twoI)
                val dNumX = psub (pmul (pderiv numX, denX), pmul (numX, pderiv denX))
                val dDenX = pmul (denX, denX)
                (* Y = [ 2 * dNumX * y + (a1*x + a3)*dNumX - (a1*numX*denX + a3*dDenX) ] / (2 * dDenX) *)
                val linA13 = pnorm (Vector.fromList [a3, a1])
                val n1 = dNumX
                val n0Raw = psub (pmul (linA13, dNumX),
                                  padd (pmul (pconst a1, pmul (numX, denX)),
                                        pmul (pconst a3, dDenX)))
                val n0 = pmul (pconst inv2, n0Raw)
              in
                (n1, n0, dDenX)
              end
            else
              (* Char 2: Y = y - sum ( (a1 x + a3) B(x_Q)/(x-x_Q)^3 + (y v_Q + (a1 x_Q + a3)(x_Q^2 + a4))/(x-x_Q)^2 + a1 v_Q/(x-x_Q) ) *)
              let
                val linA13 = pnorm (Vector.fromList [a3, a1])
                val polyC2 = pmul (linA13, pnorm (Vector.fromList [a4, zero, one]))
                val (_, rC2) = if degQ > 0 then PolyCtx.divRem ctx (pmul (polyC2, dQ), polyQ) else (zeroP, zeroP)
                val rV2 = psub (pmul (rV, dQ), pmul (pderiv rV, polyQ))
                val rC2_2 = psub (pmul (rC2, dQ), pmul (pderiv rC2, polyQ))
                val dQ2 = pderiv polyQ2
                val term3Num =
                  let
                    val t = psub (pmul (rB2Term, dQ), pmul (pderiv rB2Term, polyQ))
                    (* - d/dx(rB2Term / Q^2) = 2 * sum B(x_Q)/(x-x_Q)^3, in char 2 we need 1/(x-x_Q)^3!
                       Instead: (rB * Q' - rB' * Q) = S2, and -(S2' Q - 2 S2 Q') / Q^3?
                       In char 2, 2 = 0, so sum B(x_Q)/(x-x_Q)^3 via (rB'' Q^2 ...)/2 fails!
                       Instead compute sum B(x_Q)/(x-x_Q)^3 in char 2 via partial fraction with Q:
                       Wait: B(x) = a1^2 x^2 + a3^2 = (a1 x + a3)^2 in char 2!
                       And in char 2, sum_{x_Q} (a1 x_Q + a3)^2 / (x - x_Q)^3 * (a1 x + a3):
                       Notice (d/dx)^2 [sum g(x_Q)/(x-x_Q)] / 2 fails in char 2, BUT:
                       Since Q(x) = prod (x - x_Q), Q'(x)/Q(x) = sum 1/(x - x_Q).
                       Actually Q(x + t) mod t^4 gives sum 1/(x - x_Q)^k for k=1,2,3 without dividing by 2!
                       Wait: sum_r g(r)/(x - r)^3 = (g(x)*C_3(x)) mod Q(x)??
                       Check: let P_3(x) = coeff of t^2 in Q(x - t) = Q''(x)/2! No, in Q(x - t) = sum (-1)^k Q^{(k)}(x)/k! t^k,
                       Q^{(2)}/2! is the Hasse derivative H_2(Q), which has integer coeffs (binom(i, 2) * q_i * x^{i-2})! *)
                    val hasse2Q = pnorm (Vector.tabulate (Int.max (0, degQ - 1), fn i =>
                      let val k = i + 2 val bin = k * (k - 1) div 2
                      in mul (fromI (IntInf.fromInt bin), polyCoeff (polyQ, k)) end))
                    val hasse3Q = pnorm (Vector.tabulate (Int.max (0, degQ - 2), fn i =>
                      let val k = i + 3 val bin = k * (k - 1) * (k - 2) div 6
                      in mul (fromI (IntInf.fromInt bin), polyCoeff (polyQ, k)) end))
                    val numS3 = psub (padd (pmul (pmul (dQ, dQ), dQ), pmul (polyQ, pmul (polyQ, hasse3Q))),
                                      pmul (polyQ, pmul (dQ, hasse2Q)))
                    (* Compute sum h(r)^3 / (x - r)^3 for h(x) = a1 x + a3 without dividing by 2:
                       g(x) = h(x)^3 => g'(x) = a1 * h(x)^2 = a1 * B(x), H_2(g)(x) = a1^2 * h(x). *)
                    val gPoly = pmul (linA13, pmul (linA13, linA13))
                    val gDeriv = pmul (pconst a1, polyB)
                    val gHasse2 = pmul (pconst (mul (a1, a1)), linA13)
                    val (_, rGd) = if degQ > 0 then PolyCtx.divRem ctx (pmul (gDeriv, dQ), polyQ) else (zeroP, zeroP)
                    val n2Gd = psub (pmul (rGd, dQ), pmul (pderiv rGd, polyQ))
                    val (_, n1Gh2) = if degQ > 0 then PolyCtx.divRem ctx (pmul (gHasse2, dQ), polyQ) else (zeroP, zeroP)
                    val polyQ3Tmp = pmul (polyQ2, polyQ)
                    val (_, gS3) = if degQ > 0 then PolyCtx.divRem ctx (pmul (gPoly, numS3), polyQ3Tmp) else (zeroP, zeroP)
                    val _ = t
                  in
                    if degQ = 0 then zeroP
                    else psub (psub (gS3, pmul (polyQ, n2Gd)), pmul (polyQ2, n1Gh2))
                  end
                val _ = dQ2
                val polyQ3 = pmul (polyQ2, polyQ)
                val polyT2 = pmul (polyT, polyT)
                val den = pmul (polyQ3, polyT2)
                (* Y = y * (1 - rV2/Q^2 - rtPoly/T^2) - (rV*a1/Q + rC2_2/Q^2 + term3Num / Q^3) *)
                val n1 =
                  padd (den,
                        padd (pmul (rV2, pmul (polyQ, polyT2)),
                              pmul (rtPoly, polyQ3)))
                val n0 =
                  padd (pmul (polyQ3, char2TNum0),
                        pmul (polyT2,
                              padd (pmul (pmul (pconst a1, rV), polyQ2),
                                    padd (pmul (rC2_2, polyQ),
                                          term3Num))))
              in
                (n1, pneg n0, den)
              end
          val mapY = (yNum1, yNum0, zeroP, yDen0)
        in
          {degree = degree, target = targetW, mapX = mapX, mapY = mapY}
        end
    end

  fun isogenyApplyCtx (ctx : 'a RingCtx.field_ctx) (iso : 'a isogeny_map, p : 'a point) : 'a point =
    case p of
      Inf => Inf
    | Affine (x, y) =>
        let
          val r = #ring ctx
          val add = #add r
          val mul = #mul r
          val divF = #divF ctx
          val numX = RatFunc.numerator (#mapX iso)
          val denX = RatFunc.denominator (#mapX iso)
          val dx = PolyCtx.eval r (denX, x)
        in
          if #isZero r dx then Inf
          else
            let
              val nx = PolyCtx.eval r (numX, x)
              val x' = divF (nx, dx)
              val (n1, n0, d1, d0) = #mapY iso
              val dy = add (mul (PolyCtx.eval r (d1, x), y), PolyCtx.eval r (d0, x))
            in
              if #isZero r dy then Inf
              else
                let
                  val ny = add (mul (PolyCtx.eval r (n1, x), y), PolyCtx.eval r (n0, x))
                  val y' = divF (ny, dy)
                in
                  Affine (x', y')
                end
            end
        end

  (* Miller function f_{m, P}(Q) assuming Q not in <P> *)
  fun millerEval (ctx : 'a RingCtx.field_ctx, w : 'a weierstrass,
                  p : 'a point, q : 'a point, m : IntInf.int) : 'a option =
    let
      val r = #ring ctx
      val one = #one r
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val isZero = #isZero r
      val equal = #equal r
      val fromI = #fromInt r
      val divF = #divF ctx
      val {a1, a2, a3, a4, ...} = w
    in
      case (p, q) of
        (Inf, _) => SOME one
      | (_, Inf) => SOME one
      | (Affine _, Affine (xq, yq)) =>
          let
            fun bitsOf k =
              let
                fun go (n, acc) =
                  if n = zeroI then acc
                  else
                    let val (q', rem) = IntInf.quotRem (n, twoI)
                    in go (q', (rem <> zeroI) :: acc) end
              in
                go (k, [])
              end
            fun evalLine (a : 'a point, b : 'a point) : 'a =
              case (a, b) of
                (Inf, _) => one
              | (_, Inf) => one
              | (Affine (x1, y1), Affine (x2, y2)) =>
                  if equal (x1, x2) then
                    let
                      val den = add (y1, add (y2, add (mul (a1, x1), a3)))
                    in
                      if isZero den then sub (xq, x1)
                      else
                        let
                          val num =
                            sub (add (mul (fromI threeI, mul (x1, x1)),
                                      add (mul (fromI twoI, mul (a2, x1)), a4)),
                                 mul (a1, y1))
                          val lam = divF (num, den)
                        in
                          sub (sub (yq, y1), mul (lam, sub (xq, x1)))
                        end
                    end
                  else
                    let
                      val lam = divF (sub (y2, y1), sub (x2, x1))
                    in
                      sub (sub (yq, y1), mul (lam, sub (xq, x1)))
                    end
            fun evalVert (a : 'a point) : 'a =
              case a of
                Inf => one
              | Affine (xa, _) => sub (xq, xa)
            val bs = bitsOf m
          in
            case bs of
              [] => SOME one
            | _ :: rest =>
                let
                  fun step (bit, (tPt, fNum, fDen)) =
                    let
                      val l1 = evalLine (tPt, tPt)
                      val t2 = addCtx ctx (w, tPt, tPt)
                      val v1 = evalVert t2
                      val fN1 = mul (mul (fNum, fNum), l1)
                      val fD1 = mul (mul (fDen, fDen), v1)
                    in
                      if isZero fN1 orelse isZero fD1 then NONE
                      else if bit then
                        let
                          val l2 = evalLine (t2, p)
                          val t3 = addCtx ctx (w, t2, p)
                          val v2 = evalVert t3
                          val fN2 = mul (fN1, l2)
                          val fD2 = mul (fD1, v2)
                        in
                          if isZero fN2 orelse isZero fD2 then NONE
                          else SOME (t3, fN2, fD2)
                        end
                      else SOME (t2, fN1, fD1)
                    end
                  fun loop ([], (_, fNum, fDen)) = SOME (divF (fNum, fDen))
                    | loop (b :: bs', state) =
                        (case step (b, state) of
                           NONE => NONE
                         | SOME state' => loop (bs', state'))
                in
                  loop (rest, (p, one, one))
                end
          end
    end

  fun weilPairingCtx (ctx : 'a RingCtx.field_ctx)
        (w : 'a weierstrass, p : 'a point, q : 'a point, m : IntInf.int) : 'a =
    if IntInf.< (m, oneI) then
      MathError.raiseError (MathError.Domain, "Ell.weilPairingCtx", "order m must be >= 1")
    else if not (isOnCurveCtx ctx (w, p)) orelse not (isOnCurveCtx ctx (w, q)) then
      MathError.raiseError (MathError.Domain, "Ell.weilPairingCtx", "point not on curve")
    else
      case (mulCtx ctx (w, p, m), mulCtx ctx (w, q, m)) of
        (Inf, Inf) =>
          if m = oneI then #one (#ring ctx)
          else
            (case (p, q) of
               (Inf, _) => #one (#ring ctx)
             | (_, Inf) => #one (#ring ctx)
             | _ =>
                 (case (millerEval (ctx, w, p, q, m), millerEval (ctx, w, q, p, m)) of
                    (SOME fpq, SOME fqp) =>
                      let
                        val ratio = #divF ctx (fpq, fqp)
                      in
                        if IntInf.rem (m, twoI) = oneI then #neg (#ring ctx) ratio
                        else ratio
                      end
                  | _ => #one (#ring ctx)))
      | _ => MathError.raiseError (MathError.Domain, "Ell.weilPairingCtx", "points must be m-torsion")

  (* ---- Section 2: Rational Curves, Tate's Algorithm, Minimal Models, Root Numbers ---- *)

  val ratCtx : Rational.t RingCtx.field_ctx = RingCtx.ratFieldCtx

  fun initQ {model : Rational.t weierstrass, prec : int} : curve_q =
    let
      val inv = invariantsCtx ratCtx model
    in
      {model = model,
       b2 = #b2 inv, b4 = #b4 inv, b6 = #b6 inv, b8 = #b8 inv,
       c4 = #c4 inv, c6 = #c6 inv, disc = #disc inv, j = #j inv,
       prec = prec}
    end

  fun modelQ (e : curve_q) : Rational.t weierstrass = #model e

  fun ordinateQ (e : curve_q, x : Rational.t) : Rational.t list =
    let
      val {a1, a2, a3, a4, a6} = #model e
      val b = Rational.+ (Rational.* (a1, x), a3)
      val x2 = Rational.* (x, x)
      val x3 = Rational.* (x2, x)
      val c = Rational.+ (Rational.+ (x3, Rational.* (a2, x2)), Rational.+ (Rational.* (a4, x), a6))
      val disc = Rational.+ (Rational.* (b, b), Rational.* (Rational.fromInt 4, c))
      val sgn = Rational.sign disc
    in
      if sgn < 0 then []
      else if sgn = 0 then [Rational./ (Rational.~ b, Rational.fromInt 2)]
      else
        case (MathBits.isSquare (Rational.num disc), MathBits.isSquare (Rational.den disc)) of
          (SOME sn, SOME sd) =>
            let
              val s = Rational.make (sn, sd)
              val twoR = Rational.fromInt 2
              val y1 = Rational./ (Rational.- (Rational.~ b, s), twoR)
              val y2 = Rational./ (Rational.+ (Rational.~ b, s), twoR)
            in
              if Rational.<= (y1, y2) then [y1, y2] else [y2, y1]
            end
        | _ => []
    end

  fun modelFromC4C6 (c4 : Rational.t, c6 : Rational.t) : Rational.t weierstrass =
    let
      val r48 = Rational.fromInt 48
      val r864 = Rational.fromInt 864
    in
      {a1 = Rational.zero,
       a2 = Rational.zero,
       a3 = Rational.zero,
       a4 = Rational./ (Rational.~ c4, r48),
       a6 = Rational./ (Rational.~ c6, r864)}
    end

  (* Aronhold S and T invariants for general plane cubic (length 10):
     [c00, c10, c01, c20, c11, c02, c30, c21, c12, c03] representing sum c_{ij} x^i y^j z^(3-i-j). *)
  fun aronholdC4C6 (coeffs : Rational.t vector) : Rational.t * Rational.t =
    let
      val g = fn i => Vector.sub (coeffs, i)
      val r3 = Rational.fromInt 3
      val r6 = Rational.fromInt 6
      val r2 = Rational.fromInt 2
      val a = g 6 and b = g 9 and cc = g 0
      val a2 = Rational./ (g 7, r3) and a3 = Rational./ (g 3, r3)
      val b1 = Rational./ (g 8, r3) and b3 = Rational./ (g 5, r3)
      val c1 = Rational./ (g 1, r3) and c2 = Rational./ (g 2, r3)
      val m = Rational./ (g 4, r6)

      fun sVal (va, vb, vc, va2, va3, vb1, vb3, vc1, vc2, vm) =
        let
          val op + = Rational.+
          val op - = Rational.-
          val op * = Rational.*
          val t1 = va * vb * vc * vm
          val t2 = va * vb * vc1 * vc2 + va * vc * vb1 * vb3 + vb * vc * va2 * va3
          val t3 = va * vb3 * vb3 * vc1 + va * vc2 * vc2 * vb1
                 + vb * va3 * va3 * vc2 + vb * vc1 * vc1 * va2
                 + vc * va2 * va2 * vb3 + vc * vb1 * vb1 * va3
          val t4 = r3 * vm * (va2 * vb3 * vc1 + va3 * vb1 * vc2)
          val t5 = r2 * vm * vm * (va2 * vc2 + va3 * vb3 + vb1 * vc1)
          val t6 = vm * vm * vm * vm
          val t7 = va2 * vb1 * vc1 * vc2 + va3 * vc1 * vb1 * vb3 + vb3 * vc2 * va2 * va3
          val t8 = va2 * va2 * vc2 * vc2 + va3 * va3 * vb3 * vb3 + vb1 * vb1 * vc1 * vc1
          val t9 = vm * (va * vb3 * vc2 + vb * va3 * vc1 + vc * va2 * vb1)
        in
          t1 - t2 + t3 - t4 + t5 - t6 + t7 - t8 - t9
        end

      val s0 = sVal (a, b, cc, a2, a3, b1, b3, c1, c2, m)
      val c4 = Rational.* (Rational.fromInt (~1296), s0)

      (* Compute Hessian cubic H(x,y,z) = det(M(x,y,z)) where M_{ij} = (1/6) d^2 F / dx_i dx_j *)
      val m11 = (a, a2, a3)
      val m12 = (a2, b1, m)
      val m13 = (a3, m, c1)
      val m22 = (b1, b, b3)
      val m23 = (m, b3, c2)
      val m33 = (c1, c2, cc)
      val _ = (m11, m12, m13, m22, m23, m33)

      (* Cubic in (x, y, z) represented as (c300, c030, c003, c210, c201, c120, c021, c102, c012, c111) *)
      fun mulLin ((x1, y1, z1), (x2, y2, z2)) =
        (* quadratic: (x^2, y^2, z^2, xy, xz, yz) *)
        (Rational.* (x1, x2),
         Rational.* (y1, y2),
         Rational.* (z1, z2),
         Rational.+ (Rational.* (x1, y2), Rational.* (y1, x2)),
         Rational.+ (Rational.* (x1, z2), Rational.* (z1, x2)),
         Rational.+ (Rational.* (y1, z2), Rational.* (z1, y2)))

      fun subQuad ((a1,b1q,c1q,d1,e1,f1), (a2q,b2q,c2q,d2,e2,f2)) =
        (Rational.- (a1, a2q), Rational.- (b1q, b2q), Rational.- (c1q, c2q),
         Rational.- (d1, d2), Rational.- (e1, e2), Rational.- (f1, f2))

      fun mulLinQuad ((lx, ly, lz), (qx2, qy2, qz2, qxy, qxz, qyz)) =
        let
          val op + = Rational.+
          val op * = Rational.*
        in
          (lx * qx2,
           ly * qy2,
           lz * qz2,
           lx * qxy + ly * qx2,
           lx * qxz + lz * qx2,
           lx * qy2 + ly * qxy,
           ly * qyz + lz * qy2,
           lx * qz2 + lz * qxz,
           ly * qz2 + lz * qyz,
           lx * qyz + ly * qxz + lz * qxy)
        end

      fun addCub ((a1,b1c,c1c,d1,e1,f1,g1,h1,i1,j1), (a2c,b2c,c2c,d2,e2,f2,g2,h2,i2,j2)) =
        (Rational.+ (a1, a2c), Rational.+ (b1c, b2c), Rational.+ (c1c, c2c),
         Rational.+ (d1, d2), Rational.+ (e1, e2), Rational.+ (f1, f2),
         Rational.+ (g1, g2), Rational.+ (h1, h2), Rational.+ (i1, i2),
         Rational.+ (j1, j2))

      fun subCub (p, q) =
        let val (a2c,b2c,c2c,d2,e2,f2,g2,h2,i2,j2) = q
        in addCub (p, (Rational.~ a2c, Rational.~ b2c, Rational.~ c2c,
                       Rational.~ d2, Rational.~ e2, Rational.~ f2,
                       Rational.~ g2, Rational.~ h2, Rational.~ i2, Rational.~ j2))
        end

      val detT1 = mulLinQuad (m11, subQuad (mulLin (m22, m33), mulLin (m23, m23)))
      val detT2 = mulLinQuad (m12, subQuad (mulLin (m12, m33), mulLin (m13, m23)))
      val detT3 = mulLinQuad (m13, subQuad (mulLin (m12, m23), mulLin (m13, m22)))
      val (ha, hb, hc, h210, h201, h120, h021, h102, h012, h111) =
        addCub (subCub (detT1, detT2), detT3)
      val ha2 = Rational./ (h210, r3) and ha3 = Rational./ (h201, r3)
      val hb1 = Rational./ (h120, r3) and hb3 = Rational./ (h021, r3)
      val hc1 = Rational./ (h102, r3) and hc2 = Rational./ (h012, r3)
      val hm = Rational./ (h111, r6)

      (* Directional derivative D_{vH} S(v) via finite difference at t=1 and t=-1:
         Wait: S is homogeneous degree 4, so S(v + t h) = S + t D + t^2 Q + t^3 C + t^4 S(h),
         Wait: (S(v + h) - S(v - h)) = 2 D + 2 C; using t = +-1, +-2 gives D exactly! *)
      fun evalAtT t =
        sVal (Rational.+ (a, Rational.* (t, ha)),
              Rational.+ (b, Rational.* (t, hb)),
              Rational.+ (cc, Rational.* (t, hc)),
              Rational.+ (a2, Rational.* (t, ha2)),
              Rational.+ (a3, Rational.* (t, ha3)),
              Rational.+ (b1, Rational.* (t, hb1)),
              Rational.+ (b3, Rational.* (t, hb3)),
              Rational.+ (c1, Rational.* (t, hc1)),
              Rational.+ (c2, Rational.* (t, hc2)),
              Rational.+ (m, Rational.* (t, hm)))
      val sp1 = evalAtT Rational.one
      val sm1 = evalAtT (Rational.fromInt (~1))
      val sp2 = evalAtT (Rational.fromInt 2)
      val sm2 = evalAtT (Rational.fromInt (~2))
      (* D + C = (sp1 - sm1)/2, 2 D + 8 C = (sp2 - sm2)/2 => 6 D = 8*(sp1-sm1)/2 - (sp2-sm2)/2 *)
      val dc1 = Rational./ (Rational.- (sp1, sm1), r2)
      val dc2 = Rational./ (Rational.- (sp2, sm2), r2)
      val dS = Rational./ (Rational.- (Rational.* (Rational.fromInt 8, dc1), dc2), r6)
      val c6 = Rational.* (Rational.fromInt 34992, dS)
    in
      (c4, c6)
    end

  fun fromEqn (coeffs : Rational.t vector, basePointOpt : (Rational.t * Rational.t) option)
        : Rational.t weierstrass =
    let
      val len = Vector.length coeffs
      fun quarticJacobian (q0, q1, q2, q3, q4) : Rational.t weierstrass =
        let
          val op + = Rational.+
          val op - = Rational.-
          val op * = Rational.*
          val r4 = Rational.fromInt 4
          val a2 = q2
          val a4 = q1 * q3 - r4 * q4 * q0
          val a6 = q4 * q1 * q1 + q0 * q3 * q3 - r4 * q4 * q2 * q0
        in
          {a1 = Rational.zero, a2 = a2, a3 = Rational.zero, a4 = a4, a6 = a6}
        end
      fun shiftQuartic (q0, q1, q2, q3, q4, x0) =
        let
          val op + = Rational.+
          val op * = Rational.*
          val r2 = Rational.fromInt 2
          val r3 = Rational.fromInt 3
          val r4 = Rational.fromInt 4
          val r6 = Rational.fromInt 6
          val x02 = x0 * x0
          val x03 = x02 * x0
          val x04 = x02 * x02
          val p0 = q4 * x04 + q3 * x03 + q2 * x02 + q1 * x0 + q0
          val p1 = r4 * q4 * x03 + r3 * q3 * x02 + r2 * q2 * x0 + q1
          val p2 = r6 * q4 * x02 + r3 * q3 * x0 + q2
          val p3 = r4 * q4 * x0 + q3
        in
          (p0, p1, p2, p3, q4)
        end
    in
      if len = 5 then
        let
          val q0 = Vector.sub (coeffs, 0)
          val q1 = Vector.sub (coeffs, 1)
          val q2 = Vector.sub (coeffs, 2)
          val q3 = Vector.sub (coeffs, 3)
          val q4 = Vector.sub (coeffs, 4)
          val (p0, p1, p2, p3, p4) =
            case basePointOpt of
              NONE => (q0, q1, q2, q3, q4)
            | SOME (x0, y0) =>
                let
                  val s = shiftQuartic (q0, q1, q2, q3, q4, x0)
                in
                  if Rational.* (y0, y0) <> #1 s then
                    MathError.raiseError (MathError.Domain, "Ell.fromEqn", "base point not on quartic")
                  else s
                end
          val w = quarticJacobian (p0, p1, p2, p3, p4)
        in
          ignore (invariantsCtx ratCtx w);
          w
        end
      else if len = 10 then
        let
          val g = fn i => Vector.sub (coeffs, i)
          val (c00, c10, c01, c20, c11, c02, c30, c21, c12, c03) =
            (g 0, g 1, g 2, g 3, g 4, g 5, g 6, g 7, g 8, g 9)
        in
          case basePointOpt of
            NONE =>
              let
                val (c4, c6) = aronholdC4C6 coeffs
                val w = modelFromC4C6 (c4, c6)
              in
                ignore (invariantsCtx ratCtx w);
                w
              end
          | SOME (x0, y0) =>
              let
                val op + = Rational.+
                val op - = Rational.-
                val op * = Rational.*
                fun evalC (x, y) =
                  c00 + c10*x + c01*y + c20*x*x + c11*x*y + c02*y*y
                  + c30*x*x*x + c21*x*x*y + c12*x*y*y + c03*y*y*y
              in
                if not (Rational.isZero (evalC (x0, y0))) then
                  MathError.raiseError (MathError.Domain, "Ell.fromEqn", "base point not on cubic")
                else
                  let
                    val r2 = Rational.fromInt 2
                    val r3 = Rational.fromInt 3
                    (* Shift (x0, y0) -> (0, 0) *)
                    val d10 = c10 + r2*c20*x0 + c11*y0 + r3*c30*x0*x0 + r2*c21*x0*y0 + c12*y0*y0
                    val d01 = c01 + c11*x0 + r2*c02*y0 + c21*x0*x0 + r2*c12*x0*y0 + r3*c03*y0*y0
                    val d20 = c20 + r3*c30*x0 + c21*y0
                    val d11 = c11 + r2*c21*x0 + r2*c12*y0
                    val d02 = c02 + c12*x0 + r3*c03*y0
                    val (e10, e01, e20, e11, e02, e30, e21, e12, e03) =
                      if not (Rational.isZero d01) then
                        (d10, d01, d20, d11, d02, c30, c21, c12, c03)
                      else
                        (d01, d10, d02, d11, d20, c03, c12, c21, c30)
                  in
                    if Rational.isZero e01 then
                      (* Singular at base point; fall back to Aronhold Jacobian *)
                      let
                        val (c4, c6) = aronholdC4C6 coeffs
                        val w = modelFromC4C6 (c4, c6)
                      in
                        ignore (invariantsCtx ratCtx w);
                        w
                      end
                    else
                      (* Substitute y = (y' - e10 x) / e01 so tangent at (0,0) is y' = 0 *)
                      let
                        val k = Rational.~ (Rational./ (e10, e01))
                        val k2 = k * k
                        val k3 = k2 * k
                        val inv1 = Rational.inv e01
                        val inv2 = inv1 * inv1
                        val inv3 = inv2 * inv1
                        val p20 = e20 + e11*k + e02*k2
                        val p11 = (e11 + r2*e02*k) * inv1
                        val p02 = e02 * inv2
                        val p30 = e30 + e21*k + e12*k2 + e03*k3
                        val p21 = (e21 + r2*e12*k + r3*e03*k2) * inv1
                        val p12 = (e12 + r3*e03*k) * inv2
                        val p03 = e03 * inv3
                        (* y + (p20 + p11 t + p02 t^2) x + (p30 + p21 t + p12 t^2 + p03 t^3) x^2 = 0 with y = t x
                           gives discriminant (p20 + p11 t + p02 t^2)^2 - 4 t (p30 + p21 t + p12 t^2 + p03 t^3) *)
                        val r4 = Rational.fromInt 4
                        val q0 = p20 * p20
                        val q1 = r2 * p20 * p11 - r4 * p30
                        val q2 = p11 * p11 + r2 * p20 * p02 - r4 * p21
                        val q3 = r2 * p11 * p02 - r4 * p12
                        val q4 = p02 * p02 - r4 * p03
                        val w = quarticJacobian (q0, q1, q2, q3, q4)
                      in
                        ignore (invariantsCtx ratCtx w);
                        w
                      end
                  end
              end
        end
      else
        MathError.raiseError (MathError.DimensionMismatch, "Ell.fromEqn",
          "expected 5 quartic or 10 cubic coefficients")
    end

  fun integralModel (e : curve_q) : curve_q * Rational.t change =
    let
      val {a1, a2, a3, a4, a6} = #model e
      val denLcm =
        Rational.lcm (Rational.den a1,
          Rational.lcm (Rational.den a2,
            Rational.lcm (Rational.den a3,
              Rational.lcm (Rational.den a4, Rational.den a6))))
    in
      if denLcm = oneI then
        (e, {u = Rational.one, r = Rational.zero, s = Rational.zero, t = Rational.zero})
      else
        let
          val {factors, ...} = FactorInt.factorInt denLcm
          val pairs = [(a1, 1), (a2, 2), (a3, 3), (a4, 4), (a6, 6)]
          val scaleD =
            List.foldl (fn ((p, _), acc) =>
              let
                val kMax =
                  List.foldl (fn ((ai, deg), m) =>
                    case valRat (ai, p) of
                      NONE => m
                    | SOME v =>
                        if v >= 0 then m
                        else Int.max (m, (~v + deg - 1) div deg)) 0 pairs
              in
                IntInf.* (acc, powInf (p, kMax))
              end) oneI factors
          val u = Rational.make (oneI, scaleD)
          val ch = {u = u, r = Rational.zero, s = Rational.zero, t = Rational.zero}
          val w' = changeCurveCtx ratCtx (#model e, ch)
        in
          (initQ {model = w', prec = #prec e}, ch)
        end
    end

  (* Detailed Tate's algorithm at rational prime p, returning local_red plus split flag for I_n *)
  fun localRedDetailed (e : curve_q, p : IntInf.int) : local_red * bool =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Ell.localRed", "p must be prime")
    else
      let
        val rFromI = Rational.fromIntInf

        fun compCh (c1, c2) = changeComposeCtx ratCtx (c1, c2)
        fun appCh (w, ch) = changeCurveCtx ratCtx (w, ch)
        val idCh : Rational.t change =
          {u = Rational.one, r = Rational.zero, s = Rational.zero, t = Rational.zero}

        (* Step 0: make p-integral *)
        val pairs = [(#a1 (#model e), 1), (#a2 (#model e), 2), (#a3 (#model e), 3),
                     (#a4 (#model e), 4), (#a6 (#model e), 6)]
        val kDen =
          List.foldl (fn ((ai, deg), m) =>
            case valRat (ai, p) of
              NONE => m
            | SOME v => if v >= 0 then m else Int.max (m, (~v + deg - 1) div deg)) 0 pairs
        val ch0 =
          if kDen = 0 then idCh
          else {u = Rational.make (oneI, powInf (p, kDen)),
                r = Rational.zero, s = Rational.zero, t = Rational.zero}
        val w0 = appCh (#model e, ch0)

        fun valP x = case valRat (x, p) of NONE => 1000000 | SOME v => v
        fun modP x = ratModP ("Ell.localRed", x, p)

        (* Count distinct roots in F_p of quadratic c2*T^2 + c1*T + c0 = 0 mod p (c2 <> 0 mod p) *)
        fun quadRootsModP (c2 : IntInf.int, c1 : IntInf.int, c0 : IntInf.int) : IntInf.int list =
          let
            val a = modPos (c2, p)
            val b = modPos (c1, p)
            val c = modPos (c0, p)
          in
            if p = twoI then
              let
                val r0 = if c = zeroI then [zeroI] else []
                val r1 = if modPos (IntInf.+ (IntInf.+ (a, b), c), twoI) = zeroI then [oneI] else []
              in
                r0 @ r1
              end
            else if a = zeroI then
              if b = zeroI then [] else [modPos (IntInf.* (IntInf.~ c, invModP ("Ell.localRed", b, p)), p)]
            else
              let
                val disc = modPos (IntInf.- (IntInf.* (b, b), IntInf.* (fourI, IntInf.* (a, c))), p)
                val inv2a = invModP ("Ell.localRed", IntInf.* (twoI, a), p)
              in
                case sqrtModP (disc, p) of
                  NONE => []
                | SOME s =>
                    if s = zeroI then [modPos (IntInf.* (IntInf.~ b, inv2a), p)]
                    else
                      let
                        val x1 = modPos (IntInf.* (IntInf.+ (IntInf.~ b, s), inv2a), p)
                        val x2 = modPos (IntInf.* (IntInf.- (IntInf.~ b, s), inv2a), p)
                      in
                        if x1 = x2 then [x1] else [x1, x2]
                      end
              end
          end

        fun quadHasDistinctRootsBar (c2 : IntInf.int, c1 : IntInf.int, c0 : IntInf.int) : bool =
          if p = twoI then modPos (c1, twoI) <> zeroI
          else
            let
              val a = modPos (c2, p)
              val b = modPos (c1, p)
              val c = modPos (c0, p)
              val disc = modPos (IntInf.- (IntInf.* (b, b), IntInf.* (fourI, IntInf.* (a, c))), p)
            in
              disc <> zeroI
            end

        (* Factor monic cubic T^3 + c2 T^2 + c1 T + c0 mod p: returns (distinctCount, doubleRootOpt, tripleRootOpt, fPRootCount) *)
        fun analyzeCubicModP (c2 : IntInf.int, c1 : IntInf.int, c0 : IntInf.int)
              : int * IntInf.int option * IntInf.int option * int =
          let
            val ff = FiniteField.init (p, 1)
            val fctx = FiniteField.finiteFieldCtx ff
            val rCtx = #ring (#field fctx)
            val poly =
              PolyCtx.normalize rCtx (Vector.fromList
                [FiniteField.ofInt (ff, c0),
                 FiniteField.ofInt (ff, c1),
                 FiniteField.ofInt (ff, c2),
                 FiniteField.one ff])
            val (_, facs) = PolyCtx.factorFiniteField fctx poly
            val fpRoots =
              List.foldl (fn ((fac, mult), acc) =>
                if PolyCtx.degree fac = 1 then acc + 1 else acc) 0 facs
            fun getRoot fac =
              let
                val c = Vector.sub (fac, 0)
                val cs = FiniteField.toCoeffs (ff, FiniteField.neg (ff, c))
              in
                if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
              end
            val totalMults = List.map (fn (fac, mult) => (PolyCtx.degree fac, mult, fac)) facs
          in
            case totalMults of
              [(1, 3, fac)] => (1, NONE, SOME (getRoot fac), fpRoots)
            | [(1, 2, fac2), (1, 1, _)] => (2, SOME (getRoot fac2), NONE, fpRoots)
            | [(1, 1, _), (1, 2, fac2)] => (2, SOME (getRoot fac2), NONE, fpRoots)
            | _ => (3, NONE, NONE, fpRoots)
          end

        fun loop (w : Rational.t weierstrass, chAcc : Rational.t change) : local_red * bool =
          let
            val inv = invariantsCtx ratCtx w
            val vDisc = valP (#disc inv)
          in
            if vDisc = 0 then
              ({condExp = 0, kodairaCode = "I0", change = chAcc, tamagawa = 1}, false)
            else
              (* Move singular point mod p to (0, 0) *)
              let
                val {a1, a2, a3, a4, a6} = w
                val (r0, t0) =
                  if p = twoI then
                    let
                      val A1 = modP a1 and A2 = modP a2 and A3 = modP a3
                      val A4 = modP a4 and A6 = modP a6
                      fun isSing (x, y) =
                        let
                          val fx = modPos (IntInf.+ (IntInf.* (x, IntInf.+ (IntInf.* (x, x), IntInf.* (A2, x))),
                                                     IntInf.+ (IntInf.* (A4, x), A6)), twoI)
                          val fy = modPos (IntInf.+ (IntInf.* (y, y),
                                                     IntInf.* (y, IntInf.+ (IntInf.* (A1, x), A3))), twoI)
                          val dx = modPos (IntInf.+ (IntInf.+ (IntInf.* (x, x), A4), IntInf.* (A1, y)), twoI)
                          val dy = modPos (IntInf.+ (IntInf.* (A1, x), A3), twoI)
                        in
                          fx = fy andalso dx = zeroI andalso dy = zeroI
                        end
                      val pts = [(zeroI, zeroI), (zeroI, oneI), (oneI, zeroI), (oneI, oneI)]
                      val (rx, ry) = case List.find isSing pts of SOME pt => pt | NONE => (zeroI, zeroI)
                    in
                      (rFromI rx, rFromI ry)
                    end
                  else if p = threeI then
                    let
                      val A1 = modP a1 and A2 = modP a2 and A3 = modP a3
                      val A4 = modP a4 and A6 = modP a6
                      fun findX (x : IntInf.int) =
                        if IntInf.>= (x, threeI) then (zeroI, zeroI)
                        else
                          let
                            val y = modPos (IntInf.+ (IntInf.* (A1, x), A3), threeI) (* -b/2 = b mod 3 *)
                            val lhs = modPos (IntInf.+ (IntInf.* (y, y),
                                                        IntInf.* (y, IntInf.+ (IntInf.* (A1, x), A3))), threeI)
                            val rhs = modPos (IntInf.+ (IntInf.* (x, IntInf.+ (IntInf.* (x, x), IntInf.* (A2, x))),
                                                        IntInf.+ (IntInf.* (A4, x), A6)), threeI)
                            val dx = modPos (IntInf.- (IntInf.+ (IntInf.* (twoI, IntInf.* (A2, x)), A4),
                                                       IntInf.* (A1, y)), threeI)
                          in
                            if lhs = rhs andalso dx = zeroI then (x, y)
                            else findX (IntInf.+ (x, oneI))
                          end
                      val (rx, ry) = findX zeroI
                    in
                      (rFromI rx, rFromI ry)
                    end
                  else
                    let
                      val c4m = modP (#c4 inv)
                      val b2m = modP (#b2 inv)
                      val x0m =
                        if c4m = zeroI then
                          modPos (IntInf.* (IntInf.~ b2m, invModP ("Ell.localRed", twelveI, p)), p)
                        else
                          let
                            val c6m = modP (#c6 inv)
                            val num = IntInf.~ (IntInf.+ (c6m, IntInf.* (b2m, c4m)))
                            val den = IntInf.* (twelveI, c4m)
                          in
                            modPos (IntInf.* (num, invModP ("Ell.localRed", den, p)), p)
                          end
                      val y0Num = IntInf.~ (IntInf.+ (IntInf.* (modP a1, x0m), modP a3))
                      val y0m = modPos (IntInf.* (y0Num, invModP ("Ell.localRed", twoI, p)), p)
                    in
                      (rFromI x0m, rFromI y0m)
                    end
                val ch1 = {u = Rational.one, r = r0, s = Rational.zero, t = t0}
                val w1 = appCh (w, ch1)
                val chAcc1 = compCh (chAcc, ch1)
                val inv1 = invariantsCtx ratCtx w1
              in
                (* Step 2: p | b2? If p \nmid b2, multiplicative I_v *)
                if valP (#b2 inv1) = 0 then
                  let
                    val isSplit =
                      if p = twoI then modP (#a2 w1) = zeroI
                      else ArithFn.kronecker (modP (#b2 inv1), p) = 1
                    val tam =
                      if isSplit then vDisc
                      else if vDisc mod 2 = 0 then 2 else 1
                  in
                    ({condExp = 1, kodairaCode = "I" ^ Int.toString vDisc,
                      change = chAcc1, tamagawa = tam}, isSplit)
                  end
                (* Step 3: p^2 | a6? *)
                else if valP (#a6 w1) < 2 then
                  ({condExp = vDisc, kodairaCode = "II", change = chAcc1, tamagawa = 1}, false)
                else
                  (* Step 4: make p | a1 and p | a2 via s shift *)
                  let
                        val s0 =
                          if p = twoI then rFromI (modP (#a2 w1))
                          else
                            let val a1m = modP (#a1 w1)
                            in rFromI (modPos (IntInf.* (IntInf.~ a1m, invModP ("Ell.localRed", twoI, p)), p)) end
                        val ch2 = {u = Rational.one, r = Rational.zero, s = s0, t = Rational.zero}
                        val w2 = appCh (w1, ch2)
                        val chAcc2 = compCh (chAcc1, ch2)
                        val inv2 = invariantsCtx ratCtx w2
                      in
                        if valP (#b8 inv2) < 3 then
                          ({condExp = vDisc - 1, kodairaCode = "III",
                            change = chAcc2, tamagawa = 2}, false)
                        else if valP (#b6 inv2) < 3 then
                          let
                            val a3_1 = modP (ratDivP (#a3 w2, p, 1))
                            val a6_2 = modP (ratDivP (#a6 w2, p, 2))
                            val nRoots = List.length (quadRootsModP (oneI, a3_1, IntInf.~ a6_2))
                            val tam = if nRoots = 2 then 3 else 1
                          in
                            ({condExp = vDisc - 2, kodairaCode = "IV",
                              change = chAcc2, tamagawa = tam}, false)
                          end
                        else
                          (* Step 6: shift y by t = p*t1 so p^2 | a3 and p^3 | a6 *)
                          let
                            val tShift =
                              if p = twoI then
                                let val a6_2 = modP (ratDivP (#a6 w2, twoI, 2))
                                in rFromI (IntInf.* (twoI, a6_2)) end
                              else
                                let
                                  val a3_1 = modP (ratDivP (#a3 w2, p, 1))
                                  val t1 = modPos (IntInf.* (IntInf.~ a3_1, invModP ("Ell.localRed", twoI, p)), p)
                                in
                                  rFromI (IntInf.* (p, t1))
                                end
                            val ch3 = {u = Rational.one, r = Rational.zero, s = Rational.zero, t = tShift}
                            val w3 = appCh (w2, ch3)
                            val chAcc3 = compCh (chAcc2, ch3)
                            val c2m = modP (ratDivP (#a2 w3, p, 1))
                            val c1m = modP (ratDivP (#a4 w3, p, 2))
                            val c0m = modP (ratDivP (#a6 w3, p, 3))
                            val (nDist, dblOpt, tripOpt, fpRoots) = analyzeCubicModP (c2m, c1m, c0m)
                          in
                            if nDist = 3 then
                              ({condExp = vDisc - 4, kodairaCode = "I*0",
                                change = chAcc3, tamagawa = 1 + fpRoots}, false)
                            else
                              case dblOpt of
                                SOME r1 =>
                                  (* Step 7: I*n loop *)
                                  let
                                    val ch4 = {u = Rational.one, r = rFromI (IntInf.* (p, r1)),
                                               s = Rational.zero, t = Rational.zero}
                                    val w4 = appCh (w3, ch4)
                                    val chAcc4 = compCh (chAcc3, ch4)
                                    fun inLoop (n : int, wn : Rational.t weierstrass,
                                                chn : Rational.t change) : local_red * bool =
                                      if n mod 2 = 1 then
                                        let
                                          val k = (n + 3) div 2
                                          val a3_k = modP (ratDivP (#a3 wn, p, k))
                                          val a6_k = modP (ratDivP (#a6 wn, p, n + 3))
                                        in
                                          if quadHasDistinctRootsBar (oneI, a3_k, IntInf.~ a6_k) then
                                            let
                                              val nR = List.length (quadRootsModP (oneI, a3_k, IntInf.~ a6_k))
                                              val tam = if nR = 2 then 4 else 2
                                            in
                                              ({condExp = vDisc - 4 - n,
                                                kodairaCode = "I*" ^ Int.toString n,
                                                change = chn, tamagawa = tam}, false)
                                            end
                                          else
                                            let
                                              val y0 =
                                                case quadRootsModP (oneI, a3_k, IntInf.~ a6_k) of
                                                  r0' :: _ => r0'
                                                | [] => zeroI
                                              val tStep = rFromI (IntInf.* (powInf (p, k), y0))
                                              val chStep = {u = Rational.one, r = Rational.zero,
                                                            s = Rational.zero, t = tStep}
                                            in
                                              inLoop (n + 1, appCh (wn, chStep), compCh (chn, chStep))
                                            end
                                        end
                                      else
                                        let
                                          val k = n div 2
                                          val a2_1 = modP (ratDivP (#a2 wn, p, 1))
                                          val a4_k = modP (ratDivP (#a4 wn, p, k + 2))
                                          val a6_k = modP (ratDivP (#a6 wn, p, 2 * k + 3))
                                        in
                                          if quadHasDistinctRootsBar (a2_1, a4_k, a6_k) then
                                            let
                                              val nR = List.length (quadRootsModP (a2_1, a4_k, a6_k))
                                              val tam = if nR = 2 then 4 else 2
                                            in
                                              ({condExp = vDisc - 4 - n,
                                                kodairaCode = "I*" ^ Int.toString n,
                                                change = chn, tamagawa = tam}, false)
                                            end
                                          else
                                            let
                                              val x0 =
                                                case quadRootsModP (a2_1, a4_k, a6_k) of
                                                  r0' :: _ => r0'
                                                | [] => zeroI
                                              val rStep = rFromI (IntInf.* (powInf (p, k + 1), x0))
                                              val chStep = {u = Rational.one, r = rStep,
                                                            s = Rational.zero, t = Rational.zero}
                                            in
                                              inLoop (n + 1, appCh (wn, chStep), compCh (chn, chStep))
                                            end
                                        end
                                  in
                                    inLoop (1, w4, chAcc4)
                                  end
                              | NONE =>
                                  (* Triple root r1 *)
                                  let
                                    val r1 = case tripOpt of SOME v => v | NONE => zeroI
                                    val ch4 = {u = Rational.one, r = rFromI (IntInf.* (p, r1)),
                                               s = Rational.zero, t = Rational.zero}
                                    val w4 = appCh (w3, ch4)
                                    val chAcc4 = compCh (chAcc3, ch4)
                                    val a3_2 = modP (ratDivP (#a3 w4, p, 2))
                                    val a6_4 = modP (ratDivP (#a6 w4, p, 4))
                                  in
                                    if quadHasDistinctRootsBar (oneI, a3_2, IntInf.~ a6_4) then
                                      let
                                        val nR = List.length (quadRootsModP (oneI, a3_2, IntInf.~ a6_4))
                                        val tam = if nR = 2 then 3 else 1
                                      in
                                        ({condExp = vDisc - 6, kodairaCode = "IV*",
                                          change = chAcc4, tamagawa = tam}, false)
                                      end
                                    else
                                      let
                                        val y0 =
                                          case quadRootsModP (oneI, a3_2, IntInf.~ a6_4) of
                                            r0' :: _ => r0'
                                          | [] => zeroI
                                        val ch5 = {u = Rational.one, r = Rational.zero,
                                                   s = Rational.zero, t = rFromI (IntInf.* (IntInf.* (p, p), y0))}
                                        val w5 = appCh (w4, ch5)
                                        val chAcc5 = compCh (chAcc4, ch5)
                                      in
                                        if valP (#a4 w5) < 4 then
                                          ({condExp = vDisc - 7, kodairaCode = "III*",
                                            change = chAcc5, tamagawa = 2}, false)
                                        else if valP (#a6 w5) < 6 then
                                          ({condExp = vDisc - 8, kodairaCode = "II*",
                                            change = chAcc5, tamagawa = 1}, false)
                                        else
                                          (* Step 11: non-minimal, scale u = p *)
                                          let
                                            val chScale = {u = rFromI p, r = Rational.zero,
                                                           s = Rational.zero, t = Rational.zero}
                                          in
                                            loop (appCh (w5, chScale), compCh (chAcc5, chScale))
                                          end
                                      end
                                  end
                          end
                  end
              end
          end
      in
        loop (w0, ch0)
      end

  fun localRed (e : curve_q, p : IntInf.int) : local_red =
    #1 (localRedDetailed (e, p))

  (* Canonical global minimal model via Connell's closed-form formula from (c4_min, c6_min) *)
  fun canonicalModelFromC4C6 (c4Min : IntInf.int, c6Min : IntInf.int) : Rational.t weierstrass =
    let
      val negC6 = IntInf.~ c6Min
      val a1I = modPos (negC6, twoI)
      val b2Mod3 = modPos (negC6, threeI)
      val a2I =
        let
          val a1Sq = IntInf.* (a1I, a1I)
          fun tryA2 k =
            if modPos (IntInf.+ (a1Sq, IntInf.* (fourI, k)), threeI) = b2Mod3 then k
            else tryA2 (IntInf.+ (k, oneI))
        in
          tryA2 (IntInf.fromInt (~1))
        end
      val b2I = IntInf.+ (IntInf.* (a1I, a1I), IntInf.* (fourI, a2I))
      val b4I = IntInf.quot (IntInf.- (IntInf.* (b2I, b2I), c4Min), twentyFourI)
      val b6I =
        IntInf.quot (IntInf.+ (IntInf.- (IntInf.~ (IntInf.* (b2I, IntInf.* (b2I, b2I))), c6Min),
                               IntInf.* (thirtySixI, IntInf.* (b2I, b4I))),
                     IntInf.fromInt 216)
      val a3I = modPos (b6I, twoI)
      val a4I = IntInf.quot (IntInf.- (b4I, IntInf.* (a1I, a3I)), twoI)
      val a6I = IntInf.quot (IntInf.- (b6I, IntInf.* (a3I, a3I)), fourI)
    in
      {a1 = Rational.fromIntInf a1I,
       a2 = Rational.fromIntInf a2I,
       a3 = Rational.fromIntInf a3I,
       a4 = Rational.fromIntInf a4I,
       a6 = Rational.fromIntInf a6I}
    end

  fun changeBetween (wFrom : Rational.t weierstrass, wTo : Rational.t weierstrass, u : Rational.t)
        : Rational.t change =
    let
      val op + = Rational.+
      val op - = Rational.-
      val op * = Rational.*
      val op / = Rational./
      val u2 = u * u
      val u3 = u2 * u
      val s = (u * (#a1 wTo) - (#a1 wFrom)) / Rational.fromInt 2
      val r = (u2 * (#a2 wTo) - (#a2 wFrom) + s * (#a1 wFrom) + s * s) / Rational.fromInt 3
      val t = (u3 * (#a3 wTo) - (#a3 wFrom) - r * (#a1 wFrom)) / Rational.fromInt 2
    in
      {u = u, r = r, s = s, t = t}
    end

  fun globalRedFull (e : curve_q) : curve_q * global_red =
    let
      val (eInt, chInt) = integralModel e
      val discInt = Rational.num (#disc eInt)
      val c4Int = Rational.num (#c4 eInt)
      val c6Int = Rational.num (#c6 eInt)
      val {factors, ...} = FactorInt.factorInt discInt
      val (uScale, localPairs) =
        List.foldr (fn ((p, _), (uAcc, lrs)) =>
          let
            val lr = localRed (eInt, p)
            val up = Rational.num (#u (#change lr))
          in
            (IntInf.* (uAcc, up), (p, lr) :: lrs)
          end) (oneI, []) factors
      val u2 = IntInf.* (uScale, uScale)
      val u4 = IntInf.* (u2, u2)
      val u6 = IntInf.* (u4, u2)
      val c4Min = IntInf.quot (c4Int, u4)
      val c6Min = IntInf.quot (c6Int, u6)
      val wMin = canonicalModelFromC4C6 (c4Min, c6Min)
      val eMin = initQ {model = wMin, prec = #prec e}
      val chIntToMin = changeBetween (#model eInt, wMin, Rational.fromIntInf uScale)
      val chTotal = changeComposeCtx ratCtx (chInt, chIntToMin)

      (* Filter localReds to primes dividing minimal discriminant (condExp > 0) and update changes *)
      val (condAcc, tamAcc, activeReds) =
        List.foldl (fn ((p, lr), (cAcc, tAcc, reds)) =>
          if #condExp lr = 0 then (cAcc, tAcc, reds)
          else
            let
              val cAcc' = IntInf.* (cAcc, powInf (p, #condExp lr))
              val tAcc' = IntInf.* (tAcc, IntInf.fromInt (#tamagawa lr))
              val lrTotal = {
                condExp = #condExp lr,
                kodairaCode = #kodairaCode lr,
                change = changeComposeCtx ratCtx (chInt, #change lr),
                tamagawa = #tamagawa lr
              }
            in
              (cAcc', tAcc', (p, lrTotal) :: reds)
            end) (oneI, oneI, []) localPairs
    in
      (eMin,
       {conductor = condAcc,
        change = chTotal,
        tamagawaProd = tamAcc,
        localReds = List.rev activeReds})
    end

  fun globalRed (e : curve_q) : global_red = #2 (globalRedFull e)

  fun minimalModel (e : curve_q) : curve_q * Rational.t change =
    let
      val (eMin, gr) = globalRedFull e
    in
      (eMin, #change gr)
    end

  fun minimalDisc (e : curve_q) : IntInf.int =
    Rational.num (#disc (#1 (minimalModel e)))

  fun tamagawa (e : curve_q, pOpt : IntInf.int option) : IntInf.int =
    case pOpt of
      NONE => #tamagawaProd (globalRed e)
    | SOME p => IntInf.fromInt (#tamagawa (localRed (e, p)))

  fun twist (e : curve_q, disc : IntInf.int) : curve_q =
    if disc = zeroI then
      MathError.raiseError (MathError.Domain, "Ell.twist", "twist discriminant cannot be zero")
    else
      let
        val m4 = modPos (disc, fourI)
        val d = if m4 = zeroI orelse m4 = oneI then disc else IntInf.* (fourI, disc)
        val eps = modPos (d, twoI)
        val {a1, a2, a3, a4, a6} = #model e
        val b2 = #b2 e and b4 = #b4 e and b6 = #b6 e
        val dR = Rational.fromIntInf d
        val epsR = Rational.fromIntInf eps
        val d2R = Rational.* (dR, dR)
        val d3R = Rational.* (d2R, dR)
        val r2 = Rational.fromInt 2
        val r4 = Rational.fromInt 4
        val a1' = Rational.* (epsR, a1)
        val a2' = Rational./ (Rational.- (Rational.* (dR, b2), Rational.* (epsR, Rational.* (a1, a1))), r4)
        val a3' = Rational.* (epsR, Rational.* (dR, a3))
        val a4' = Rational./ (Rational.- (Rational.* (d2R, b4), Rational.* (epsR, Rational.* (dR, Rational.* (a1, a3)))), r2)
        val a6' = Rational./ (Rational.- (Rational.* (d3R, b6), Rational.* (epsR, Rational.* (d2R, Rational.* (a3, a3)))), r4)
      in
        initQ {model = {a1 = a1', a2 = a2', a3 = a3', a4 = a4', a6 = a6'}, prec = #prec e}
      end

  fun minimalTwist (e : curve_q) : IntInf.int =
    let
      val (eMin, gr) = globalRedFull e
      val baseCond = #conductor gr
      (* Collect odd primes where E has additive I*n reduction (twisting by p removes p^2 or lowers to p) *)
      val oddPrimes =
        List.mapPartial (fn (p, lr) =>
          if p >= threeI andalso String.isPrefix "I*" (#kodairaCode lr) then SOME p
          else NONE) (#localReds gr)
      val oddProd = List.foldl IntInf.* oneI oddPrimes
      val oddBase =
        if modPos (oddProd, fourI) = oneI then [oddProd, IntInf.~ oddProd]
        else [IntInf.~ oddProd, oddProd]
      val candDiscs =
        let
          val raw =
            List.concat (List.map (fn s =>
              let
                val s4 = if modPos (s, fourI) = oneI then [s] else []
              in
                s4 @ [IntInf.* (IntInf.fromInt (~4), s),
                      IntInf.* (eightI, s),
                      IntInf.* (IntInf.fromInt (~8), s)]
              end) oddBase)
        in
          sortUniqueInf (oneI :: raw)
        end
      fun better ((c1, d1), (c2, d2)) =
        case IntInf.compare (c1, c2) of
          LESS => true
        | GREATER => false
        | EQUAL =>
            (case IntInf.compare (IntInf.abs d1, IntInf.abs d2) of
               LESS => true
             | GREATER => false
             | EQUAL => IntInf.> (d1, d2))
      val best =
        List.foldl (fn (d, (bestC, bestD)) =>
          let
            val cond =
              if d = oneI then baseCond
              else #conductor (globalRed (twist (eMin, d)))
          in
            if better ((cond, d), (bestC, bestD)) then (cond, d) else (bestC, bestD)
          end) (baseCond, oneI) candDiscs
    in
      #2 best
    end

  fun rootNoLocal (e : curve_q, p : IntInf.int) : int =
    let
      val (lr, isSplit) = localRedDetailed (e, p)
      val fp = #condExp lr
      val kod = #kodairaCode lr
    in
      if fp = 0 then 1
      else if fp = 1 then (if isSplit then ~1 else 1)
      else
        let
          val wMin = changeCurveCtx ratCtx (#model e, #change lr)
          val inv = invariantsCtx ratCtx wMin
          val c4 = Rational.num (#c4 inv)
          val c6 = Rational.num (#c6 inv)
          val disc = Rational.num (#disc inv)
          fun valUnit x =
            if x = zeroI then (99, zeroI)
            else case MathBits.valuation (x, p) of SOME (v, u) => (v, u) | NONE => (99, zeroI)
          val (k4, c4p) = valUnit c4
          val (k6, c6p) = valUnit c6
          val (kd, dp) = valUnit disc
        in
          if IntInf.>= (p, fiveI) then
            if kod = "III" orelse kod = "III*" then ArithFn.kronecker (IntInf.fromInt (~2), p)
            else if kod = "IV" orelse kod = "IV*" then ArithFn.kronecker (IntInf.fromInt (~3), p)
            else ArithFn.kronecker (IntInf.fromInt (~1), p)
          else if p = threeI then
            if k4 = 0 then ~(ArithFn.kronecker (c6p, threeI))
            else if fp = 2 then
              if kod = "III" orelse kod = "III*" then 1 else ~1
            else if fp = 4 then
              if kod = "II" orelse kod = "II*" then 1 else ~(ArithFn.kronecker (dp, threeI))
            else if fp = 5 then
              if kod = "IV*" then ArithFn.kronecker (c6p, threeI)
              else ~(ArithFn.kronecker (c6p, threeI))
            else
              (* Wild reduction at p = 3, f_3 = 3 (Halberstadt Proposition 3.2) *)
              let
                val r9 = modPos (c6p, nineI)
              in
                if kod = "IV" then Int.* (ArithFn.kronecker (c6p, threeI), ArithFn.kronecker (dp, threeI))
                else if kod = "II" then
                  if k4 >= 3 then (if r9 = oneI orelse r9 = twoI then ~1 else 1)
                  else if k6 >= 4 then ~(ArithFn.kronecker (c4p, threeI)) * ArithFn.kronecker (c6p, threeI)
                  else (if r9 = fourI orelse r9 = eightI then 1 else ~1)
                else if kod = "IV*" then
                  if k6 >= 7 then ~(ArithFn.kronecker (c6p, threeI))
                  else if k4 >= 5 then (if r9 = oneI orelse r9 = twoI then 1 else ~1)
                  else (if r9 = fourI orelse r9 = eightI then 1 else ~1)
                else
                  (* II* with f_3 = 3 *)
                  if k4 >= 5 then ArithFn.kronecker (c6p, threeI)
                  else if k6 >= 7 then ~(ArithFn.kronecker (c4p, threeI)) * ArithFn.kronecker (c6p, threeI)
                  else ArithFn.kronecker (c6p, threeI)
              end
          else
            (* p = 2, fp >= 2 (Halberstadt Proposition 3.1) *)
            let
              fun eps x = if x = zeroI then 1 else ArithFn.kronecker (IntInf.fromInt (~1), x)
              fun eta x = if x = zeroI then 1 else ArithFn.kronecker (twoI, x)
              fun bit (x, b) =
                let val m = modPos (x, powInf (twoI, b + 1))
                in if IntInf.>= (m, powInf (twoI, b)) then ~1 else 1 end
              val e4 = eps c4p and h4 = eta c4p
              val e6 = eps c6p and h6 = eta c6p
              val ed = eps dp and hd = eta dp
            in
              if fp = 2 then ~1
              else if fp = 3 then
                if kod = "III" then
                  if k4 = 4 then ~(h4 * h6) else ~h6
                else if kod = "I*1" then
                  if k4 = 4 then h6 * hd else e4 * h6
                else if kod = "III*" then h6 * ed
                else ~h6 (* II* *)
              else if fp = 4 then
                if kod = "II" then
                  if k4 = 4 then e4 else if k4 = 5 then 1 else ~1
                else if kod = "I*0" then
                  if k4 = 4 then ~e6 else if k4 = 6 then 1 else ~1
                else if kd >= 12 andalso (kod = "I*2" orelse kod = "I*3" orelse kod = "I*4" orelse kod = "I*5" orelse kod = "I*6" orelse kod = "II*") then ~1
                else 1 (* I*1, I*2 with kd=10,11 *)
              else if fp = 5 then
                let
                  val c4m4 = modPos (c4p, fourI)
                  val c6m4 = modPos (c6p, fourI)
                in
                  if kod = "III" then
                    if k6 = 7 then ~(bit (c4p, 3) * bit (c6p, 1))
                    else if k6 = 8 then bit (c4p, 2) * bit (c4p, 3)
                    else ~(bit (c4p, 2) * bit (c4p, 3))
                  else if kod = "I*0" then
                    if c6m4 = threeI then ~(bit (c4p, 3))
                    else ~(bit (c4p, 3) * ed)
                  else if kod = "I*3" then
                    if c6p = zeroI orelse k6 >= 11 then bit (c4p, 2)
                    else ~(bit (c4p, 2) * bit (c4p, 3) * e6)
                  else if kod = "III*" then
                    if c4m4 = oneI then h6 else h6 * e6
                  else (* I*7, II* etc *)
                    if c6p = zeroI then ~(bit (c4p, 2) * bit (c4p, 3))
                    else if c6m4 = oneI then bit (c4p, 2) * bit (c4p, 3) * bit (c6p, 2)
                    else bit (c4p, 2) * bit (c4p, 3)
                end
              else if fp = 6 then
                if kod = "II" then
                  if k4 = 4 then (if k6 = 7 then 1 else ~1)
                  else if k4 = 5 then ~e4
                  else e6
                else if kod = "I*0" then
                  if k4 = 6 then ~(e4 * e6) else e6
                else if kod = "I*2" then (if k6 = 10 then 1 else ~1)
                else if kod = "I*4" then e6 * ed
                else if kod = "I*5" then ~ed
                else if kod = "I*6" then ~e6
                else e6 (* II* *)
              else if fp = 7 then
                let
                  val c4m4 = modPos (c4p, fourI)
                  val c6m4 = modPos (c6p, fourI)
                in
                  if kod = "II" then
                    if c6m4 = oneI then ~(bit (c6p, 2))
                    else ~(bit (c4p, 2) * bit (c6p, 2))
                  else if kod = "III" then
                    if c4m4 = oneI andalso c6m4 = oneI then ~(bit (c6p, 2))
                    else bit (c6p, 2)
                  else if kod = "III*" then
                    if c4m4 = oneI then ~e6
                    else bit (c4p, 2)
                  else (* I*2 / I*3 / I*4 / I*5 / I*6 *)
                    if c6m4 = oneI then ~(bit (c4p, 3))
                    else ~(bit (c4p, 2) * bit (c4p, 3))
                end
              else (* fp = 8 *)
                if kod = "III" then
                  if k6 = 8 then e6 * hd else e4 * h4
                else if c6p = zeroI then ~(e4 * h4) else bit (c6p, 3) (* III* *)
            end
        end
    end

  fun rootNo (e : curve_q, pOpt : IntInf.int option) : int =
    case pOpt of
      SOME p =>
        if p = zeroI then ~1
        else if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Ell.rootNo", "p must be prime or NONE")
        else rootNoLocal (e, p)
    | NONE =>
        let
          val gr = globalRed e
          val prod = List.foldl (fn ((p, _), acc) => acc * rootNoLocal (e, p)) (~1) (#localReds gr)
        in
          prod
        end

  (* ---- Section 3: Finite Fields, BSGS, Schoof-Elkies-Atkin (SEA), Pairings ---- *)

  fun initFf (f : FiniteField.field, w : FiniteField.elt weierstrass) : curve_ff =
    let
      val ctx = FiniteField.fieldCtx f
      val fctx = FiniteField.finiteFieldCtx f
      val inv = invariantsCtx ctx w
    in
      {ff = f, ctx = ctx, fctx = fctx, model = w,
       b2 = #b2 inv, b4 = #b4 inv, b6 = #b6 inv, b8 = #b8 inv,
       c4 = #c4 inv, c6 = #c6 inv, disc = #disc inv, j = #j inv}
    end

  fun toShortWeierstrassFf (e : curve_ff)
        : (FiniteField.elt * FiniteField.elt) option =
    let
      val f = #ff e
      val p = FiniteField.prime f
    in
      if IntInf.< (p, fiveI) then NONE
      else
        let
          val r = #ring (#ctx e)
          val divF = #divF (#ctx e)
          val neg = #neg r
          val a = divF (neg (#c4 e), FiniteField.ofInt (f, IntInf.fromInt 48))
          val b = divF (neg (#c6 e), FiniteField.ofInt (f, IntInf.fromInt 864))
        in
          SOME (a, b)
        end
    end

  fun ordinateFf (f : FiniteField.field, w : FiniteField.elt weierstrass, x : FiniteField.elt)
        : FiniteField.elt list =
    let
      val b = FiniteField.add (f, FiniteField.mul (f, #a1 w, x), #a3 w)
      val x2 = FiniteField.mul (f, x, x)
      val x3 = FiniteField.mul (f, x2, x)
      val c =
        FiniteField.add (f,
          FiniteField.add (f, x3, FiniteField.mul (f, #a2 w, x2)),
          FiniteField.add (f, FiniteField.mul (f, #a4 w, x), #a6 w))
      val p = FiniteField.prime f
    in
      if p = twoI then
        (* Solve y^2 + b*y = c over F_{2^n} *)
        if FiniteField.isZero b then
          (case FiniteField.sqrtOpt (f, c) of
             SOME y => [y]
           | NONE => [])
        else
          let
            val n = FiniteField.degree f
            val u = FiniteField.divF (f, c, FiniteField.mul (f, b, b))
            (* Trace Tr(u) = sum_{i=0}^{n-1} u^{2^i} *)
            fun trLoop (i, cur, acc) =
              if i >= n then acc
              else trLoop (i + 1, FiniteField.mul (f, cur, cur), FiniteField.add (f, acc, cur))
          in
            if not (FiniteField.isZero (trLoop (0, u, FiniteField.zero f))) then []
            else
              (* Solve t^2 + t = u via half-trace when n odd, or polynomial roots *)
              let
                val ctx = FiniteField.fieldCtx f
                val poly = PolyCtx.normalize (#ring ctx)
                             (Vector.fromList [c, b, FiniteField.one f])
                val rts = PolyCtx.rootsFiniteField (FiniteField.finiteFieldCtx f) poly
              in
                List.map #1 rts
              end
          end
      else
        let
          val four = FiniteField.ofInt (f, fourI)
          val two = FiniteField.ofInt (f, twoI)
          val disc = FiniteField.add (f, FiniteField.mul (f, b, b), FiniteField.mul (f, four, c))
        in
          if FiniteField.isZero disc then
            [FiniteField.divF (f, FiniteField.neg (f, b), two)]
          else
            case FiniteField.sqrtOpt (f, disc) of
              NONE => []
            | SOME s =>
                let
                  val y1 = FiniteField.divF (f, FiniteField.sub (f, s, b), two)
                  val y2 = FiniteField.divF (f, FiniteField.neg (f, FiniteField.add (f, b, s)), two)
                in
                  [y1, y2]
                end
        end
    end

  fun randomPointFf (e : curve_ff, rng0 : Random.gen) : FiniteField.elt point * Random.gen =
    let
      val f = #ff e
      val p = FiniteField.prime f
      val n = FiniteField.degree f
      val pBound = if IntInf.> (p, IntInf.fromInt 1000000000) then 1000000000 else IntInf.toInt p
      fun drawField (rng : Random.gen) : FiniteField.elt * Random.gen =
        if n = 1 andalso IntInf.<= (p, IntInf.fromInt 1000000000) then
          let val (v, rng') = Random.int (0, pBound - 1) rng
          in (FiniteField.ofInt (f, IntInf.fromInt v), rng') end
        else
          let
            fun drawCoeff (i, acc, g) =
              if i >= n then (FiniteField.fromCoeffs (f, Vector.fromList (List.rev acc)), g)
              else if IntInf.<= (p, IntInf.fromInt 1000000000) then
                let val (v, g') = Random.int (0, pBound - 1) g
                in drawCoeff (i + 1, IntInf.fromInt v :: acc, g') end
              else
                let
                  val (w1, g1) = Random.word64 g
                  val (w2, g2) = Random.word64 g1
                  val big = IntInf.+ (IntInf.<< (IntInf.fromInt (Word64.toInt (Word64.andb (w1, 0wx3FFFFFFF))), 0w30),
                                      IntInf.fromInt (Word64.toInt (Word64.andb (w2, 0wx3FFFFFFF))))
                in
                  drawCoeff (i + 1, IntInf.rem (big, p) :: acc, g2)
                end
          in
            drawCoeff (0, [], rng)
          end
      fun loop (tries, rng) =
        if tries > 500 then (Inf, rng)
        else
          let
            val (x, rng1) = drawField rng
          in
            case ordinateFf (f, #model e, x) of
              y :: _ => (Affine (x, y), rng1)
            | [] => loop (tries + 1, rng1)
          end
    in
      loop (0, rng0)
    end

  fun resolveSeaDataConfig (dataCfg : MathData.config) : MathData.config =
    if MathData.hasPackage (dataCfg, MathData.SeaData) then dataCfg
    else
      let
        fun tryDir d =
          let val p = OS.Path.concat (d, "seadata")
          in OS.FileSys.isDir p handle OS.SysErr _ => false end
        val envDir =
          case OS.Process.getEnv "RUNE_PARI_DATA" of
            SOME d => if String.size d > 0 andalso tryDir d then SOME d else NONE
          | NONE => NONE
        val fallbackDir =
          case envDir of
            SOME d => SOME d
          | NONE =>
              let val d = "/home/ruud/math/pari/pari-2.19.1/data"
              in if tryDir d then SOME d else NONE end
      in
        case fallbackDir of
          SOME d => {dataDir = SOME d, budget = #budget dataCfg}
        | NONE => dataCfg
      end

  fun modularEqn (dataCfg : MathData.config, level : int) : IntPoly.t vector =
    SpecialPoly.modularPoly {
      level = level,
      inv = SpecialPoly.InvJ,
      dataCfg = resolveSeaDataConfig dataCfg
    }

  (* Exact counting by direct x enumeration for small finite fields q <= 250 *)
  fun cardDirectFf (e : curve_ff) : IntInf.int =
    let
      val f = #ff e
      val p = FiniteField.prime f
      val n = FiniteField.degree f
      val pInt = IntInf.toInt p
      fun enumElems (0, acc) = [FiniteField.fromCoeffs (f, Vector.fromList (List.rev acc))]
        | enumElems (k, acc) =
            List.concat (List.tabulate (pInt, fn c => enumElems (k - 1, IntInf.fromInt c :: acc)))
      val allX = enumElems (n, [])
    in
      List.foldl (fn (x, cnt) =>
        IntInf.+ (cnt, IntInf.fromInt (List.length (ordinateFf (f, #model e, x)))))
        oneI allX
    end

  (* BSGS order / Hasse-interval point counting for moderate q (and restricted residue t = t0 mod M) *)
  fun bsgsCardFf (e : curve_ff, tModOpt : (IntInf.int * IntInf.int) option,
                  atkinFilter : (IntInf.int * IntInf.int list) list) : IntInf.int =
    let
      val f = #ff e
      val ctx = #ctx e
      val w = #model e
      val q = FiniteField.order f
      val (sqrtQ, _) = MathBits.sqrtInt q
      val twoSqrtQ = IntInf.* (twoI, sqrtQ)
      val loCard = IntInf.- (IntInf.+ (q, oneI), twoSqrtQ)
      val hiCard = IntInf.+ (IntInf.+ (q, oneI), twoSqrtQ)

      (* Key for FiniteField.elt in binary search / sorted table *)
      fun ptKey (pt : FiniteField.elt point) : string =
        case pt of
          Inf => "O"
        | Affine (x, y) =>
            let
              fun vecKey v = String.concatWith "," (List.tabulate (Vector.length v, fn i => IntInf.toString (Vector.sub (v, i))))
            in
              vecKey (FiniteField.toCoeffs (f, x)) ^ ":" ^ vecKey (FiniteField.toCoeffs (f, y))
            end

      fun ptCmp ((k1 : string, _), (k2 : string, _)) = String.compare (k1, k2)

      fun sortTable xs =
        let
          fun split [] = ([], [])
            | split [a] = ([a], [])
            | split (a :: b :: t) = let val (l, r) = split t in (a :: l, b :: r) end
          fun merge ([], ys) = ys
            | merge (xs0, []) = xs0
            | merge (x :: xs0, y :: ys0) =
                case ptCmp (x, y) of
                  GREATER => y :: merge (x :: xs0, ys0)
                | _ => x :: merge (xs0, y :: ys0)
          fun msort [] = []
            | msort [a] = [a]
            | msort ys = let val (l, r) = split ys in merge (msort l, msort r) end
        in
          msort xs
        end

      fun lookup (arr : (string * IntInf.int) vector, key : string) : IntInf.int list =
        let
          val len = Vector.length arr
          fun bsearch (lo, hi) =
            if lo > hi then ~1
            else
              let
                val mid = (lo + hi) div 2
                val (mk, _) = Vector.sub (arr, mid)
              in
                case String.compare (key, mk) of
                  LESS => bsearch (lo, mid - 1)
                | GREATER => bsearch (mid + 1, hi)
                | EQUAL => mid
              end
          val idx = bsearch (0, len - 1)
        in
          if idx < 0 then []
          else
            let
              fun goLeft i = if i > 0 andalso #1 (Vector.sub (arr, i - 1)) = key then goLeft (i - 1) else i
              val start = goLeft idx
              fun collect (i, acc) =
                if i >= len then acc
                else
                  let val (ik, iv) = Vector.sub (arr, i)
                  in if ik = key then collect (i + 1, iv :: acc) else acc end
            in
              collect (start, [])
            end
        end

      (* Find all N in [loCard, hiCard] satisfying tModOpt and [N]P = Inf using BSGS *)
      fun bsgsWithPoint (p : FiniteField.elt point, lo : IntInf.int, hi : IntInf.int,
                         step : IntInf.int, baseCard : IntInf.int) : IntInf.int list =
        (* baseCard = q + 1 - t0 where valid N = baseCard + k * step (k in Z) *)
        let
          val kMin =
            let val diff = IntInf.- (lo, baseCard)
                val (q0, r0) = IntInf.quotRem (diff, step)
            in if IntInf.> (r0, zeroI) then IntInf.+ (q0, oneI) else q0 end
          val kMax =
            let val diff = IntInf.- (hi, baseCard)
                val (q0, r0) = IntInf.quotRem (diff, step)
            in if IntInf.< (r0, zeroI) then IntInf.- (q0, oneI) else q0 end
          val countK = IntInf.+ (IntInf.- (kMax, kMin), oneI)
        in
          if IntInf.<= (countK, zeroI) then []
          else if IntInf.<= (countK, IntInf.fromInt 20) then
            let
              fun checkK (k, acc) =
                if IntInf.> (k, kMax) then acc
                else
                  let val nCand = IntInf.+ (baseCard, IntInf.* (k, step))
                  in
                    if mulCtx ctx (w, p, nCand) = Inf then checkK (IntInf.+ (k, oneI), nCand :: acc)
                    else checkK (IntInf.+ (k, oneI), acc)
                  end
            in
              checkK (kMin, [])
            end
          else
            let
              val (m0, _) = MathBits.sqrtInt countK
              val m = IntInf.+ (m0, oneI)
              val mInt = IntInf.toInt m
              val stepPt = mulCtx ctx (w, p, step)
              fun buildBabies (j, cur, acc) =
                if j >= mInt then Vector.fromList (sortTable acc)
                else
                  let val k = ptKey (negCtx ctx (w, cur))
                  in buildBabies (j + 1, addCtx ctx (w, cur, stepPt), (k, IntInf.fromInt j) :: acc) end
              val babyVec = buildBabies (0, Inf, [])
              val giantStep = mulCtx ctx (w, stepPt, m)
              val startK = kMin
              val curStart = mulCtx ctx (w, p, IntInf.+ (baseCard, IntInf.* (startK, step)))
              val maxI = IntInf.quot (IntInf.- (kMax, kMin), m)
              fun scanGiants (i, cur, acc) =
                if IntInf.> (i, maxI) then acc
                else
                  let
                    val hits = lookup (babyVec, ptKey cur)
                    val acc' =
                      List.foldl (fn (j, a) =>
                        let
                          val k = IntInf.+ (startK, IntInf.+ (IntInf.* (i, m), j))
                        in
                          if IntInf.>= (k, kMin) andalso IntInf.<= (k, kMax) then
                            IntInf.+ (baseCard, IntInf.* (k, step)) :: a
                          else a
                        end) acc hits
                  in
                    scanGiants (IntInf.+ (i, oneI), addCtx ctx (w, cur, giantStep), acc')
                  end
            in
              sortUniqueInf (scanGiants (zeroI, curStart, []))
            end
        end

      val (step0, base0) =
        case tModOpt of
          NONE => (oneI, IntInf.+ (q, oneI))
        | SOME (t0, mMod) => (mMod, IntInf.- (IntInf.+ (q, oneI), t0))

      fun passesAtkin nCand =
        let val tCand = IntInf.- (IntInf.+ (q, oneI), nCand) in
          List.all (fn (ell, allowed) =>
            let val rem = modPos (tCand, ell)
            in List.exists (fn a => a = rem) allowed end) atkinFilter
        end

      (* Quadratic twist of E over F_q when p >= 3: #E + #E' = 2q + 2 *)
      fun makeTwist () =
        let
          val p = FiniteField.prime f
        in
          if p = twoI then NONE
          else
            let
              fun findNonSq k =
                let val d = FiniteField.ofInt (f, k)
                in if not (FiniteField.isZero d) andalso not (Option.isSome (FiniteField.sqrtOpt (f, d))) then d
                   else
                     let val d2 = FiniteField.add (f, d, FiniteField.gen f)
                     in if not (FiniteField.isZero d2) andalso not (Option.isSome (FiniteField.sqrtOpt (f, d2))) then d2
                        else findNonSq (IntInf.+ (k, oneI))
                     end
                end
              val d = findNonSq twoI
              val d2 = FiniteField.mul (f, d, d)
              val d3 = FiniteField.mul (f, d2, d)
              val r = #ring ctx
              val {a1, a2, a3, a4, a6} = w
              val b2 = #b2 e and b4 = #b4 e and b6 = #b6 e
              val f4 = FiniteField.ofInt (f, fourI)
              val f2 = FiniteField.ofInt (f, twoI)
              val wTw =
                {a1 = a1,
                 a2 = #divF ctx (#sub r (#mul r (d, b2), #mul r (a1, a1)), f4),
                 a3 = #mul r (d, a3),
                 a4 = #divF ctx (#sub r (#mul r (d2, b4), #mul r (d, #mul r (a1, a3))), f2),
                 a6 = #divF ctx (#sub r (#mul r (d3, b6), #mul r (d2, #mul r (a3, a3))), f4)}
            in
              SOME (initFf (f, wTw))
            end
        end

      val twistOpt = makeTwist ()

      fun filterLoop (candsOpt : IntInf.int list option, useTwist : bool, tries : int, rng : Random.gen) =
        case candsOpt of
          SOME [n] => n
        | _ =>
            if tries > 40 then
              (case candsOpt of SOME (n :: _) => n | _ => IntInf.+ (q, oneI))
            else
              let
                val (curveNow, isTw) =
                  if useTwist then
                    case twistOpt of SOME eTw => (eTw, true) | NONE => (e, false)
                  else (e, false)
                val (pt, rng') = randomPointFf (curveNow, rng)
              in
                case pt of
                  Inf => filterLoop (candsOpt, not useTwist, tries + 1, rng')
                | _ =>
                    let
                      val cands' =
                        case candsOpt of
                          NONE =>
                            let
                              val raw =
                                if not isTw then bsgsWithPoint (pt, loCard, hiCard, step0, base0)
                                else
                                  let
                                    (* For twist: t_tw = -t => baseCardTw = q + 1 + t0 *)
                                    val baseTw = IntInf.- (IntInf.* (twoI, IntInf.+ (q, oneI)), base0)
                                    val twCands = bsgsWithPoint (pt, loCard, hiCard, step0, baseTw)
                                  in
                                    List.map (fn nt => IntInf.- (IntInf.* (twoI, IntInf.+ (q, oneI)), nt)) twCands
                                  end
                            in
                              SOME (List.filter passesAtkin raw)
                            end
                        | SOME cs =>
                            SOME (List.filter (fn n =>
                              let
                                val nEff = if isTw then IntInf.- (IntInf.* (twoI, IntInf.+ (q, oneI)), n) else n
                              in
                                mulCtx ctx (#model curveNow, pt, nEff) = Inf
                              end) cs)
                    in
                      filterLoop (cands', not useTwist, tries + 1, rng')
                    end
              end
    in
      filterLoop (NONE, false, 0, Random.fromSeed 0w20261220)
    end

  (* ---- Schoof-Elkies-Atkin (SEA) Engine ---- *)

  (* Schoof step for prime ell >= 3 over general Weierstrass E / F_q (works in all chars >= 2) *)
  fun schoofTraceModEll (e : curve_ff, ell : int) : IntInf.int option =
    let
      val f = #ff e
      val ctx = #ctx e
      val r = #ring ctx
      val q = FiniteField.order f
      val w = #model e
      val ellInf = IntInf.fromInt ell
      val (fnPoly, polyB) = divPolParts (ctx, w, ell)
      val degF = PolyCtx.degree fnPoly
    in
      if degF <= 0 then NONE
      else
        let
          val modPoly = PolyCtx.normalize r (Vector.map (fn c => #divF ctx (c, Vector.sub (fnPoly, degF))) fnPoly)
          fun pAdd (a, b) = PolyCtx.add r (a, b)
          fun pSub (a, b) = PolyCtx.sub r (a, b)
          fun pNeg a = PolyCtx.neg r a
          fun pMul (a, b) = #2 (PolyCtx.divRem ctx (PolyCtx.mul r (a, b), modPoly))
          fun pConst c = PolyCtx.normalize r (Vector.fromList [c])
          val zeroP = PolyCtx.normalize r (Vector.fromList [])
          val oneP = pConst (#one r)
          val xPoly = PolyCtx.normalize r (Vector.fromList [#zero r, #one r])

          (* Elements of F_q[x, y] / (modPoly(x), y^2 + h(x)*y - rhs(x)) represented as u(x) + v(x)*y *)
          val {a1, a2, a3, a4, a6} = w
          val hPoly = PolyCtx.normalize r (Vector.fromList [a3, a1])
          val rhsPoly = PolyCtx.normalize r (Vector.fromList [a6, a4, a2, #one r])
          val _ = polyB

          fun rAdd ((u1, v1), (u2, v2)) = (pAdd (u1, u2), pAdd (v1, v2))
          fun rSub ((u1, v1), (u2, v2)) = (pSub (u1, u2), pSub (v1, v2))
          fun rNeg (u1, v1) = (pNeg u1, pNeg v1)
          fun rMul ((u1, v1), (u2, v2)) =
            let
              val u1u2 = pMul (u1, u2)
              val v1v2 = pMul (v1, v2)
              val uv = pAdd (pMul (u1, v2), pMul (u2, v1))
              (* y^2 = rhsPoly - hPoly * y *)
              val uOut = pAdd (u1u2, pMul (v1v2, rhsPoly))
              val vOut = pSub (uv, pMul (v1v2, hPoly))
            in
              (uOut, vOut)
            end
          fun rIsZero (u, v) = PolyCtx.degree u < 0 andalso PolyCtx.degree v < 0
          fun rEqual ((u1, v1), (u2, v2)) =
            PolyCtx.degree (pSub (u1, u2)) < 0 andalso PolyCtx.degree (pSub (v1, v2)) < 0

          (* Invert (u + v y) in R, returning NONE if gcd is non-trivial *)
          fun rInv (u, v) =
            if PolyCtx.degree v < 0 then
              if PolyCtx.degree u < 0 then NONE
              else
                let val {g, u = invU, ...} = PolyCtx.gcdExt ctx (u, modPoly)
                in if PolyCtx.degree g = 0 then SOME (invU, zeroP) else NONE end
            else
              let
                val conjU = pSub (u, pMul (v, hPoly))
                val conjV = pNeg v
                val norm = pSub (pSub (pMul (u, u), pMul (u, pMul (v, hPoly))),
                                 pMul (pMul (v, v), rhsPoly))
              in
                if PolyCtx.degree norm < 0 then NONE
                else
                  let val {g, u = invN, ...} = PolyCtx.gcdExt ctx (norm, modPoly)
                  in if PolyCtx.degree g = 0 then SOME (pMul (conjU, invN), pMul (conjV, invN)) else NONE end
              end

          datatype rpt = RInf | RAff of (FiniteField.elt PolyCtx.poly * FiniteField.elt PolyCtx.poly) * (FiniteField.elt PolyCtx.poly * FiniteField.elt PolyCtx.poly)

          val rA1 = (pConst a1, zeroP)
          val rA2 = (pConst a2, zeroP)
          val rA3 = (pConst a3, zeroP)
          val rA4 = (pConst a4, zeroP)
          val r2 = (pConst (FiniteField.ofInt (f, twoI)), zeroP)
          val r3 = (pConst (FiniteField.ofInt (f, threeI)), zeroP)

          fun ptNeg RInf = RInf
            | ptNeg (RAff (rx, ry)) = RAff (rx, rNeg (rAdd (ry, rAdd (rMul (rA1, rx), rA3))))

          fun ptAdd (RInf, pt2) = SOME pt2
            | ptAdd (pt1, RInf) = SOME pt1
            | ptAdd (RAff (x1, y1), RAff (x2, y2)) =
                if rEqual (x1, x2) then
                  let val den = rAdd (y1, rAdd (y2, rAdd (rMul (rA1, x1), rA3)))
                  in
                    if rIsZero den then SOME RInf
                    else
                      case rInv den of
                        NONE => NONE
                      | SOME invD =>
                          let
                            val x1_2 = rMul (x1, x1)
                            val num = rSub (rAdd (rMul (r3, x1_2), rAdd (rMul (r2, rMul (rA2, x1)), rA4)),
                                            rMul (rA1, y1))
                            val lam = rMul (num, invD)
                            val x3 = rSub (rSub (rAdd (rMul (lam, lam), rMul (rA1, lam)), rA2), rAdd (x1, x2))
                            val y3 = rSub (rSub (rMul (lam, rSub (x1, x3)), y1), rAdd (rMul (rA1, x3), rA3))
                          in
                            SOME (RAff (x3, y3))
                          end
                  end
                else
                  case rInv (rSub (x2, x1)) of
                    NONE => NONE
                  | SOME invD =>
                      let
                        val lam = rMul (rSub (y2, y1), invD)
                        val x3 = rSub (rSub (rAdd (rMul (lam, lam), rMul (rA1, lam)), rA2), rAdd (x1, x2))
                        val y3 = rSub (rSub (rMul (lam, rSub (x1, x3)), y1), rAdd (rMul (rA1, x3), rA3))
                      in
                        SOME (RAff (x3, y3))
                      end

          fun ptMul (pt, k : int) : rpt option =
            if k = 0 then SOME RInf
            else
              let
                val (base, m) = if k < 0 then (ptNeg pt, ~k) else (pt, k)
                fun go (cur, n, acc) =
                  if n = 0 then SOME acc
                  else
                    case (if n mod 2 = 1 then ptAdd (acc, cur) else SOME acc) of
                      NONE => NONE
                    | SOME acc' =>
                        if n = 1 then SOME acc'
                        else
                          case ptAdd (cur, cur) of
                            NONE => NONE
                          | SOME cur2 => go (cur2, n div 2, acc')
              in
                go (base, m, RInf)
              end

          (* Power of ring element (u, v) to q *)
          fun rPow ((u, v), e : IntInf.int) =
            let
              fun go (base, k, acc) =
                if k = zeroI then acc
                else
                  let
                    val (qu, rem) = IntInf.quotRem (k, twoI)
                    val acc' = if rem <> zeroI then rMul (acc, base) else acc
                  in
                    if qu = zeroI then acc' else go (rMul (base, base), qu, acc')
                  end
            in
              go ((u, v), e, (oneP, zeroP))
            end

          val xqPoly = PolyCtx.powMod ctx (xPoly, q, modPoly)
          val yqElt = rPow ((zeroP, oneP), q)
          val piP = RAff ((xqPoly, zeroP), yqElt)

          (* Compute pi^2(P) = (x^{q^2}, y^{q^2}) by composing (xqPoly, yqElt) *)
          fun substPoly (p : FiniteField.elt PolyCtx.poly, v : FiniteField.elt PolyCtx.poly) =
            let
              val d = PolyCtx.degree p
              fun go (i, acc) =
                if i < 0 then acc
                else go (i - 1, pAdd (pMul (acc, v), pConst (Vector.sub (p, i))))
            in
              if d < 0 then zeroP else go (d, zeroP)
            end
          val xq2Poly = substPoly (xqPoly, xqPoly)
          val (yqU, yqV) = yqElt
          val yqU2 = substPoly (yqU, xqPoly)
          val yqV2 = substPoly (yqV, xqPoly)
          val yq2Elt = rAdd ((yqU2, zeroP), rMul ((yqV2, zeroP), yqElt))
          val pi2P = RAff ((xq2Poly, zeroP), yq2Elt)

          val pBase = RAff ((xPoly, zeroP), (zeroP, oneP))
          val qMod = IntInf.toInt (modPos (q, ellInf))
        in
          case ptMul (pBase, qMod) of
            NONE => NONE
          | SOME qP =>
              (case ptAdd (pi2P, qP) of
                 NONE => NONE
               | SOME lhs =>
                   if lhs = RInf then SOME zeroI
                   else
                     let
                       val half = (ell - 1) div 2
                       fun search (t, cur) =
                         if t > half then NONE
                         else if cur = lhs then SOME (IntInf.fromInt t)
                         else if ptNeg cur = lhs then SOME (IntInf.fromInt (ell - t))
                         else
                           case ptAdd (cur, piP) of
                             NONE => NONE
                           | SOME nxt => search (t + 1, nxt)
                     in
                       search (1, piP)
                     end)
        end
    end

  (* Evaluate bivariate Phi_ell(X, Y) in F_q and compute partials at (X = jE, Y = jp) *)
  fun evalPhiAndDerivs (f : FiniteField.field, phi : IntPoly.t vector,
                        jE : FiniteField.elt, jp : FiniteField.elt) =
    let
      val d = Vector.length phi - 1
      (* Horner in Y for an IntPoly.t *)
      fun evalIntPolyAtY (ip : IntPoly.t, y : FiniteField.elt) : FiniteField.elt =
        let
          val deg = IntPoly.degree ip
          fun go (k, acc) =
            if k < 0 then acc
            else
              let val c = FiniteField.ofInt (f, IntPoly.coeff (ip, k))
              in go (k - 1, FiniteField.add (f, FiniteField.mul (f, acc, y), c)) end
        in
          if deg < 0 then FiniteField.zero f else go (deg, FiniteField.zero f)
        end
      val p = FiniteField.prime f
      val fctx = FiniteField.finiteFieldCtx f
      val rCtx = #ring (#field fctx)
      val polyX = PolyCtx.normalize rCtx (Vector.tabulate (d + 1, fn i => evalIntPolyAtY (Vector.sub (phi, i), jp)))
      val _ = p
      (* Evaluate X-partials and Y-partials at (jE, jp) *)
      val zero = FiniteField.zero f
      fun evalRow i yVal = evalIntPolyAtY (Vector.sub (phi, i), yVal)
      fun evalDerivY (ip : IntPoly.t, y : FiniteField.elt) =
        evalIntPolyAtY (IntPoly.deriv ip, y)
      fun evalDeriv2Y (ip : IntPoly.t, y : FiniteField.elt) =
        evalIntPolyAtY (IntPoly.derivN (ip, 2), y)

      val _ = evalRow
      fun hornerX (coeffs : FiniteField.elt vector) =
        let
          val n = Vector.length coeffs
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, FiniteField.add (f, FiniteField.mul (f, acc, jE), Vector.sub (coeffs, i)))
        in
          go (n - 1, zero)
        end

      val c0 = Vector.tabulate (d + 1, fn i => evalIntPolyAtY (Vector.sub (phi, i), jp))
      val cy = Vector.tabulate (d + 1, fn i => evalDerivY (Vector.sub (phi, i), jp))
      val cyy = Vector.tabulate (d + 1, fn i => evalDeriv2Y (Vector.sub (phi, i), jp))

      fun derivVec v =
        Vector.tabulate (Int.max (0, Vector.length v - 1), fn i =>
          FiniteField.mul (f, FiniteField.ofInt (f, IntInf.fromInt (i + 1)), Vector.sub (v, i + 1)))

      val dX = hornerX (derivVec c0)
      val dXX = hornerX (derivVec (derivVec c0))
      val dY = hornerX cy
      val dXY = hornerX (derivVec cy)
      val dYY = hornerX cyy
    in
      (polyX, {dX = dX, dY = dY, dXX = dXX, dXY = dXY, dYY = dYY})
    end

  (* Build monic kernel polynomial h(x) of degree m = (ell - 1)/2 in F_q[x] via Elkies ODE *)
  fun elkiesKernelPoly (e : curve_ff, ell : int, phi : IntPoly.t vector,
                        aCoef : FiniteField.elt, bCoef : FiniteField.elt,
                        jE : FiniteField.elt, jp : FiniteField.elt)
        : FiniteField.elt PolyCtx.poly option =
    let
      val f = #ff e
      val p = FiniteField.prime f
      val ctx = #ctx e
      val r = #ring ctx
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val neg = #neg r
      val divF = #divF ctx
      val isZero = #isZero r
      val fromI = #fromInt r
      val ellInf = IntInf.fromInt ell
      val m = (ell - 1) div 2
    in
      if IntInf.<= (p, IntInf.fromInt (2 * ell + 3)) orelse isZero jp
         orelse #equal r (jp, fromI (IntInf.fromInt 1728))
         orelse isZero aCoef orelse isZero bCoef then
        NONE
      else
        let
          val (_, {dX, dY, dXX, dXY, dYY}) = evalPhiAndDerivs (f, phi, jE, jp)
        in
          if isZero dY orelse isZero dX then NONE
          else
            let
              val c1728 = fromI (IntInf.fromInt 1728)
              val ellR = fromI ellInf
              val ell2 = mul (ellR, ellR)
              val ell4 = mul (ell2, ell2)
              val ell6 = mul (ell4, ell2)
              val e4 = mul (fromI (IntInf.fromInt (~48)), aCoef)
              val e6 = mul (fromI (IntInf.fromInt 864), bCoef)
              val ratio = divF (e6, e4)
              val rp = neg (mul (mul (divF (jE, mul (ellR, jp)), divF (dX, dY)), ratio))
              val e4p = mul (mul (rp, rp), divF (jp, sub (jp, c1728)))
              val e6p = mul (rp, e4p)
              val av = divF (neg (mul (ell4, e4p)), fromI (IntInf.fromInt 48))
              val bv = divF (mul (ell6, e6p), fromI (IntInf.fromInt 864))

              val thJ = neg (mul (jE, ratio))
              val thJp = neg (mul (ellR, mul (jp, rp)))
              val c2 = fromI twoI
              val c3 = fromI threeI
              val c4k = fromI fourI
              val c6k = fromI sixI

              val termJ =
                mul (dX, mul (jE, add (divF (mul (c2, mul (e6, e6)), mul (c3, mul (e4, e4))),
                                       divF (e4, c2))))
              val termJp =
                mul (dY, mul (ell2, mul (jp, add (divF (mul (c2, mul (e6p, e6p)), mul (c3, mul (e4p, e4p))),
                                                 divF (e4p, c2)))))
              val c0Val =
                add (add (mul (dXX, mul (thJ, thJ)),
                          add (mul (c2, mul (dXY, mul (thJ, thJp))),
                               mul (dYY, mul (thJp, thJp)))),
                     add (termJ, termJp))
              val diffE2 = divF (neg (mul (c6k, c0Val)), mul (dX, thJ))
              val p1 = divF (mul (ellR, diffE2), fromI twentyFourI)

              (* Solve ODE (dX/dx)^2 (x^3 + A x + B) = X^3 + Av X + Bv for s_1 .. s_{m-1} *)
              val sArr = Array.array (m + 2, #zero r)
              val xArr = Array.array (m + 3, #zero r)
              val uArr = Array.array (m + 3, #zero r)
              val x2Arr = Array.array (m + 3, #zero r)
              val () = Array.update (xArr, 0, #one r)
              val () = Array.update (uArr, 0, #one r)
              val () = Array.update (x2Arr, 0, #one r)

              fun solveS k =
                if k >= m then ()
                else
                  let
                    val idx = k + 1
                    fun d2At j =
                      if j = 0 then #one r
                      else if j = 1 then #zero r
                      else
                        let
                          fun sum (i, acc) =
                            if i > j then acc
                            else sum (i + 1, add (acc, mul (Array.sub (uArr, i), Array.sub (uArr, j - i))))
                        in
                          sum (0, #zero r)
                        end
                    val lhs =
                      add (d2At idx,
                           add (if idx >= 2 then mul (aCoef, d2At (idx - 2)) else #zero r,
                                if idx >= 3 then mul (bCoef, d2At (idx - 3)) else #zero r))
                    val x2Inner =
                      let
                        fun sum (i, acc) =
                          if i >= idx then acc
                          else sum (i + 1, add (acc, mul (Array.sub (xArr, i), Array.sub (xArr, idx - i))))
                      in
                        sum (1, #zero r)
                      end
                    val x3At =
                      let
                        fun sum (i, acc) =
                          if i >= idx then acc
                          else sum (i + 1, add (acc, mul (Array.sub (xArr, i), Array.sub (x2Arr, idx - i))))
                      in
                        sum (1, x2Inner)
                      end
                    val rhs =
                      add (x3At,
                           add (if idx >= 2 then mul (av, Array.sub (xArr, idx - 2)) else #zero r,
                                if idx = 3 then bv else #zero r))
                    val sk = divF (sub (lhs, rhs), fromI (IntInf.fromInt (2 * k + 3)))
                    val () = Array.update (sArr, k, sk)
                    val () = Array.update (xArr, idx, sk)
                    val () = Array.update (uArr, idx, neg (mul (fromI (IntInf.fromInt k), sk)))
                    val x2Val =
                      let
                        fun sum (i, acc) =
                          if i > idx then acc
                          else sum (i + 1, add (acc, mul (Array.sub (xArr, i), Array.sub (xArr, idx - i))))
                      in
                        sum (0, #zero r)
                      end
                    val () = Array.update (x2Arr, idx, x2Val)
                  in
                    solveS (k + 1)
                  end
              val () = solveS 1

              (* Recover Newton power sums P[1..m] from s[1..m-1] *)
              val pArr = Array.array (m + 2, #zero r)
              val () = Array.update (pArr, 0, fromI (IntInf.fromInt m))
              val () = if m >= 1 then Array.update (pArr, 1, p1) else ()
              val () =
                if m >= 2 then
                  Array.update (pArr, 2, divF (sub (Array.sub (sArr, 1), mul (mul (c2, aCoef), Array.sub (pArr, 0))), c6k))
                else ()
              fun solveP k =
                if k >= m then ()
                else
                  let
                    val sk = Array.sub (sArr, k)
                    val t1 = mul (mul (fromI (IntInf.fromInt (4 * k - 2)), aCoef), Array.sub (pArr, k - 1))
                    val t2 = mul (mul (fromI (IntInf.fromInt (4 * (k - 1))), bCoef), Array.sub (pArr, k - 2))
                    val pNext = divF (sub (sub (sk, t1), t2), fromI (IntInf.fromInt (4 * k + 2)))
                  in
                    Array.update (pArr, k + 1, pNext);
                    solveP (k + 1)
                  end
              val () = solveP 2

              (* Newton identities -> monic polynomial h(x) *)
              val eArr = Array.array (m + 1, #zero r)
              val () = Array.update (eArr, 0, #one r)
              fun buildE k =
                if k > m then ()
                else
                  let
                    fun sum (i, acc) =
                      if i > k then acc
                      else
                        let
                          val term = mul (Array.sub (eArr, k - i), Array.sub (pArr, i))
                          val acc' = if i mod 2 = 1 then add (acc, term) else sub (acc, term)
                        in
                          sum (i + 1, acc')
                        end
                    val ek = divF (sum (1, #zero r), fromI (IntInf.fromInt k))
                  in
                    Array.update (eArr, k, ek);
                    buildE (k + 1)
                  end
              val () = buildE 1
              val hPoly = PolyCtx.normalize r (Vector.tabulate (m + 1, fn deg =>
                let
                  val i = m - deg
                  val v = Array.sub (eArr, i)
                in
                  if i mod 2 = 1 then neg v else v
                end))
            in
              SOME hPoly
            end
        end
    end

  (* Given kernel polynomial h(x) in F_q[x], find eigenvalue lambda and return t mod ell *)
  fun elkiesEigenvalueTrace (e : curve_ff, ell : int, aCoef : FiniteField.elt,
                             bCoef : FiniteField.elt, hInit : FiniteField.elt PolyCtx.poly)
        : IntInf.int option =
    let
      val f = #ff e
      val ctx = #ctx e
      val r = #ring ctx
      val q = FiniteField.order f
      val ellInf = IntInf.fromInt ell
      val modP = ref hInit

      fun pAdd (a, b) = PolyCtx.add r (a, b)
      fun pSub (a, b) = PolyCtx.sub r (a, b)
      fun pNeg a = PolyCtx.neg r a
      fun pMul (a, b) = #2 (PolyCtx.divRem ctx (PolyCtx.mul r (a, b), !modP))
      fun pConst c = PolyCtx.normalize r (Vector.fromList [c])
      val zeroP = PolyCtx.normalize r (Vector.fromList [])
      val oneP = pConst (#one r)
      val xPoly = PolyCtx.normalize r (Vector.fromList [#zero r, #one r])
      val fCurve = PolyCtx.normalize r (Vector.fromList [bCoef, aCoef, #zero r, #one r])
      val pA = pConst aCoef
      val p2 = pConst (FiniteField.ofInt (f, twoI))
      val p3 = pConst (FiniteField.ofInt (f, threeI))
      val p4 = pConst (FiniteField.ofInt (f, fourI))

      fun invOrSplit (u : FiniteField.elt PolyCtx.poly) : FiniteField.elt PolyCtx.poly option =
        if PolyCtx.degree u < 0 then NONE
        else
          let
            val {g, u = invU, ...} = PolyCtx.gcdExt ctx (u, !modP)
            val dg = PolyCtx.degree g
          in
            if dg = 0 then SOME invU
            else
              (* Non-trivial factor of h found! Shrink modulus and retry *)
              (modP := g; NONE)
          end

      fun eqMod (a, b) = PolyCtx.degree (pSub (a, b)) < 0

      (* Points represented as (rx, sy) where X = rx(x), Y = y * sy(x) mod h(x) *)
      datatype ept = EInf | EAff of FiniteField.elt PolyCtx.poly * FiniteField.elt PolyCtx.poly

      fun eNeg EInf = EInf
        | eNeg (EAff (rx, sy)) = EAff (rx, pNeg sy)

      fun eAdd (EInf, qPt) = SOME qPt
        | eAdd (pPt, EInf) = SOME pPt
        | eAdd (EAff (x1, s1), EAff (x2, s2)) =
            if eqMod (x1, x2) then
              if eqMod (s1, pNeg s2) then SOME EInf
              else
                let val den = pMul (pMul (p2, fCurve), s1)
                in
                  case invOrSplit den of
                    NONE => NONE
                  | SOME invD =>
                      let
                        val num = pAdd (pMul (p3, pMul (x1, x1)), pA)
                        val lamSq = pMul (pMul (num, num), pMul (pMul (p4, pMul (fCurve, pMul (s1, s1))),
                                          (* wait: compute (num / (2 s1))^2 / fCurve *)
                                          oneP))
                        val _ = lamSq
                      in
                        case invOrSplit (pMul (p2, s1)) of
                          NONE => NONE
                        | SOME inv2s1 =>
                            case invOrSplit fCurve of
                              NONE => NONE
                            | SOME invFC =>
                                let
                                  val lamOverY = pMul (num, pMul (inv2s1, invFC))
                                  val lam2 = pMul (pMul (num, inv2s1), lamOverY)
                                  val x3 = pSub (lam2, pAdd (x1, x2))
                                  val s3 = pSub (pMul (lamOverY, pSub (x1, x3)), s1)
                                in
                                  SOME (EAff (x3, s3))
                                end
                      end
                end
            else
              case invOrSplit (pSub (x2, x1)) of
                NONE => NONE
              | SOME invDx =>
                  let
                    val dyOverY = pSub (s2, s1)
                    val lamOverY = pMul (dyOverY, invDx)
                    val lam2 = pMul (pMul (lamOverY, lamOverY), fCurve)
                    val x3 = pSub (lam2, pAdd (x1, x2))
                    val s3 = pSub (pMul (lamOverY, pSub (x1, x3)), s1)
                  in
                    SOME (EAff (x3, s3))
                  end

      val xq = PolyCtx.powMod ctx (xPoly, q, !modP)
      val yqFact = PolyCtx.powMod ctx (fCurve, IntInf.quot (IntInf.- (q, oneI), twoI), !modP)
      val piP = EAff (xq, yqFact)
      val baseP = EAff (xPoly, oneP)
      val half = (ell - 1) div 2
      val qModEll = modPos (q, ellInf)

      fun search (k, cur) =
        if k > half then NONE
        else
          case cur of
            EInf => NONE
          | EAff (rx, sy) =>
              if eqMod (#2 (PolyCtx.divRem ctx (rx, !modP)), #2 (PolyCtx.divRem ctx (xq, !modP))) then
                let
                  val sDiff = #2 (PolyCtx.divRem ctx (pSub (sy, yqFact), !modP))
                  val lam =
                    if PolyCtx.degree sDiff < 0 then IntInf.fromInt k
                    else IntInf.fromInt (ell - k)
                  val invLam = invModP ("Ell.sea", lam, ellInf)
                  val tEll = modPos (IntInf.+ (lam, IntInf.* (qModEll, invLam)), ellInf)
                in
                  SOME tEll
                end
              else
                case eAdd (cur, baseP) of
                  NONE =>
                    (* Restart search if modP shrunk *)
                    if PolyCtx.degree (!modP) < PolyCtx.degree hInit then
                      elkiesEigenvalueTrace (e, ell, aCoef, bCoef, !modP)
                    else NONE
                | SOME nxt => search (k + 1, nxt)
      val _ = (zeroP, eNeg, invOrSplit)
    in
      search (1, baseP)
    end

  (* Atkin step: given DDF degrees of Phi_ell(X, jE), determine allowed values of t mod ell *)
  fun atkinAllowedTraces (ell : int, q : IntInf.int, ddfDegs : int list) : IntInf.int list =
    let
      val ellInf = IntInf.fromInt ell
      val qMod = modPos (q, ellInf)
      val r = case ddfDegs of d :: _ => d | [] => 2
      val ff = FiniteField.init (ellInf, 1)
      val fctx = FiniteField.finiteFieldCtx ff
      val ctx = #field fctx
      val rCtx = #ring ctx
      val {factors = rFacs, ...} = FactorInt.factorInt (IntInf.fromInt r)
      val rPrimes = List.map (fn (pr, _) => r div IntInf.toInt pr) rFacs
      val rInf = IntInf.fromInt r

      fun isValidT (tInt : int) : bool =
        let
          val tInf = IntInf.fromInt tInt
          val poly = PolyCtx.normalize rCtx
                       (Vector.fromList [FiniteField.ofInt (ff, qMod),
                                         FiniteField.ofInt (ff, IntInf.~ tInf),
                                         FiniteField.one ff])
        in
          if not (PolyCtx.isIrreducibleFiniteField fctx poly) then false
          else
            let
              val xP = PolyCtx.normalize rCtx (Vector.fromList [FiniteField.zero ff, FiniteField.one ff])
              val zR = PolyCtx.powMod ctx (xP, rInf, poly)
            in
              PolyCtx.degree zR = 0 andalso
              List.all (fn rp =>
                PolyCtx.degree (PolyCtx.powMod ctx (xP, IntInf.fromInt rp, poly)) > 0) rPrimes
            end
        end

      fun collect (tInt, acc) =
        if tInt >= ell then List.rev acc
        else if isValidT tInt then collect (tInt + 1, IntInf.fromInt tInt :: acc)
        else collect (tInt + 1, acc)
    in
      collect (0, [])
    end

  fun seaCardFf (dataCfg : MathData.config, e : curve_ff) : IntInf.int =
    let
      val f = #ff e
      val p = FiniteField.prime f
      val q = FiniteField.order f
      val (sqrtQ, _) = MathBits.sqrtInt q
      val fourSqrtQ = IntInf.* (fourI, sqrtQ)
      val seaCfg = resolveSeaDataConfig dataCfg
      val hasSea = MathData.hasPackage (seaCfg, MathData.SeaData)
      val maxModularEll = if hasSea then 89 else 17
    in
      (* Fast Cornacchia CM path for j = 0 or j = 1728 over prime field F_p (p >= 5) *)
      if FiniteField.degree f = 1 andalso IntInf.>= (p, fiveI) andalso
         (FiniteField.isZero (#j e) orelse #j e = FiniteField.ofInt (f, IntInf.fromInt 1728)) then
        let
          val ctx = #ctx e
          val w = #model e
          val j = #j e
          fun findGoodPt k =
            let val x = FiniteField.ofInt (f, k) in
              case ordinateFf (f, w, x) of
                y :: _ => Affine (x, y)
              | [] => findGoodPt (IntInf.+ (k, oneI))
            end
          val pt = findGoodPt zeroI
          val cands =
            if FiniteField.isZero j then
              if IntInf.rem (p, threeI) = twoI then [zeroI]
              else
                case Qfb.cornacchia4 (threeI, p) of
                  NONE => [zeroI]
                | SOME (u, v) =>
                    let
                      val u2 = IntInf.quot (IntInf.+ (u, IntInf.* (threeI, v)), twoI)
                      val u3 = IntInf.quot (IntInf.- (u, IntInf.* (threeI, v)), twoI)
                    in
                      [u, IntInf.~ u, u2, IntInf.~ u2, u3, IntInf.~ u3]
                    end
            else
              if IntInf.rem (p, fourI) = threeI then [zeroI]
              else
                case Qfb.cornacchia (oneI, p) of
                  NONE => [zeroI]
                | SOME (u, v) =>
                    let
                      val twoU = IntInf.* (twoI, u)
                      val twoV = IntInf.* (twoI, v)
                    in
                      [twoU, IntInf.~ twoU, twoV, IntInf.~ twoV]
                    end
          val validT = List.filter (fn t => mulCtx ctx (w, pt, IntInf.- (IntInf.+ (p, oneI), t)) = Inf) cands
        in
          case validT of
            [t] => IntInf.- (IntInf.+ (p, oneI), t)
          | _ => bsgsCardFf (e, NONE, [])
        end
      else
        case toShortWeierstrassFf e of
          NONE =>
            (* Characteristic 2 or 3: Schoof over general Weierstrass up to 4*sqrt(q) *)
            let
              fun loopSchoof (ell : int, tMod : IntInf.int, mMod : IntInf.int) =
                if IntInf.> (mMod, fourSqrtQ) then
                  let
                    val halfM = IntInf.quot (mMod, twoI)
                    val t = if IntInf.> (tMod, halfM) then IntInf.- (tMod, mMod) else tMod
                  in
                    IntInf.- (IntInf.+ (q, oneI), t)
                  end
                else if IntInf.fromInt ell = p then
                  loopSchoof (IntInf.toInt (Prime.nextPrime (IntInf.fromInt (ell + 1))), tMod, mMod)
                else if IntInf.> (IntInf.quot (fourSqrtQ, mMod), IntInf.fromInt 256) then
                  case schoofTraceModEll (e, ell) of
                    SOME tEll =>
                      let
                        val (t', m') =
                          case crtPair (tMod, mMod, tEll, IntInf.fromInt ell) of
                            SOME pair => pair
                          | NONE => (tMod, mMod)
                        val nxt = IntInf.toInt (Prime.nextPrime (IntInf.fromInt (ell + 1)))
                      in
                        loopSchoof (nxt, t', m')
                      end
                  | NONE =>
                      let val nxt = IntInf.toInt (Prime.nextPrime (IntInf.fromInt (ell + 1)))
                      in loopSchoof (nxt, tMod, mMod) end
                else
                  bsgsCardFf (e, SOME (tMod, mMod), [])
            in
              loopSchoof (2, zeroI, oneI)
            end
        | SOME (aCoef, bCoef) =>
            (* SEA for p >= 5 *)
            let
              val ctx = #ctx e
              val fctx = #fctx e
              val r = #ring ctx
              val jE = #j e
              val xPoly = PolyCtx.normalize r (Vector.fromList [FiniteField.zero f, FiniteField.one f])
              val fCurve = PolyCtx.normalize r (Vector.fromList [bCoef, aCoef, FiniteField.zero f, FiniteField.one f])
              val xqCurve = PolyCtx.powMod ctx (xPoly, q, fCurve)
              val g2 = PolyCtx.gcd ctx (PolyCtx.sub r (xqCurve, xPoly), fCurve)
              val t2 = if PolyCtx.degree g2 >= 1 then zeroI else oneI

              fun seaLoop (ell : int, tMod : IntInf.int, mMod : IntInf.int,
                           atkins : (IntInf.int * IntInf.int list) list) : IntInf.int =
                if IntInf.> (mMod, fourSqrtQ) then
                  let
                    val halfM = IntInf.quot (mMod, twoI)
                    val t = if IntInf.> (tMod, halfM) then IntInf.- (tMod, mMod) else tMod
                  in
                    IntInf.- (IntInf.+ (q, oneI), t)
                  end
                else if IntInf.<= (IntInf.quot (fourSqrtQ, mMod), IntInf.fromInt 250000) andalso ell > 11 then
                  bsgsCardFf (e, SOME (tMod, mMod), atkins)
                else if ell > maxModularEll then
                  bsgsCardFf (e, SOME (tMod, mMod), atkins)
                else if IntInf.fromInt ell = p then
                  seaLoop (IntInf.toInt (Prime.nextPrime (IntInf.fromInt (ell + 1))), tMod, mMod, atkins)
                else
                  let
                    val ellInf = IntInf.fromInt ell
                    val phi = modularEqn (seaCfg, ell)
                    val (phiX, _) = evalPhiAndDerivs (f, phi, jE, jE)
                    val leadP = Vector.sub (phiX, PolyCtx.degree phiX)
                    val phiMonic = PolyCtx.normalize r (Vector.map (fn c => #divF ctx (c, leadP)) phiX)
                    val xqModPhi = PolyCtx.powMod ctx (xPoly, q, phiMonic)
                    val gcdPhi = PolyCtx.gcd ctx (PolyCtx.sub r (xqModPhi, xPoly), phiMonic)
                    val nxt = IntInf.toInt (Prime.nextPrime (IntInf.fromInt (ell + 1)))
                  in
                    if PolyCtx.degree gcdPhi >= 1 then
                      (* Elkies prime *)
                      let
                        val roots = PolyCtx.rootsFiniteField fctx gcdPhi
                        val tEllOpt =
                          case roots of
                            [] => NONE
                          | (jp, _) :: _ =>
                              (case elkiesKernelPoly (e, ell, phi, aCoef, bCoef, jE, jp) of
                                 SOME hPoly => elkiesEigenvalueTrace (e, ell, aCoef, bCoef, hPoly)
                               | NONE => NONE)
                        val tEllOpt2 =
                          case tEllOpt of
                            SOME _ => tEllOpt
                          | NONE => if ell <= 19 then schoofTraceModEll (e, ell) else NONE
                      in
                        case tEllOpt2 of
                          SOME tEll =>
                            (case crtPair (tMod, mMod, tEll, ellInf) of
                               SOME (t', m') => seaLoop (nxt, t', m', atkins)
                             | NONE => seaLoop (nxt, tMod, mMod, atkins))
                        | NONE => seaLoop (nxt, tMod, mMod, atkins)
                      end
                    else
                      (* Atkin prime *)
                      let
                        val ddf = PolyCtx.factorDdf fctx phiMonic
                        val degs = List.map #2 ddf
                        val allowed = atkinAllowedTraces (ell, q, degs)
                      in
                        seaLoop (nxt, tMod, mMod, (ellInf, allowed) :: atkins)
                      end
                  end
            in
              seaLoop (3, t2, twoI, [])
            end
    end

  fun cardFf (dataCfg : MathData.config, e : curve_ff) : IntInf.int =
    let
      val q = FiniteField.order (#ff e)
    in
      if IntInf.<= (q, IntInf.fromInt 250) then cardDirectFf e
      else if IntInf.<= (q, IntInf.fromInt 100000000) then bsgsCardFf (e, NONE, [])
      else seaCardFf (dataCfg, e)
    end

  fun traceFf (dataCfg : MathData.config, e : curve_ff) : IntInf.int =
    let
      val q = FiniteField.order (#ff e)
      val card = cardFf (dataCfg, e)
    in
      IntInf.- (IntInf.+ (q, oneI), card)
    end

  fun charPolyFf (dataCfg : MathData.config, e : curve_ff) : IntPoly.t =
    let
      val q = FiniteField.order (#ff e)
      val aq = traceFf (dataCfg, e)
    in
      IntPoly.fromCoeffs (Vector.fromList [q, IntInf.~ aq, oneI])
    end

  (* Exact order of point P given N (or factorization of N) such that [N]P = Inf *)
  fun pointOrderFromMult (ctx : 'a RingCtx.field_ctx, w : 'a weierstrass,
                          p : 'a point, multFacs : (IntInf.int * int) list, mult : IntInf.int) : IntInf.int =
    let
      fun stripPrime (ord, prime, 0) = ord
        | stripPrime (ord, prime, k) =
            let val next = IntInf.quot (ord, prime) in
              case mulCtx ctx (w, p, next) of
                Inf => stripPrime (next, prime, k - 1)
              | _ => ord
            end
    in
      List.foldl (fn ((prime, exp), ord) => stripPrime (ord, prime, exp)) mult multFacs
    end

  fun logFf (dataCfg : MathData.config, e : curve_ff, p : FiniteField.elt point,
             base : FiniteField.elt point, orderOpt : IntInf.int option) : IntInf.int option =
    let
      val ctx = #ctx e
      val w = #model e
    in
      if not (isOnCurveCtx ctx (w, p)) orelse not (isOnCurveCtx ctx (w, base)) then
        MathError.raiseError (MathError.Domain, "Ell.logFf", "point not on curve")
      else if p = Inf then SOME zeroI
      else if base = Inf then NONE
      else
        let
          val mult =
            case orderOpt of
              SOME ord =>
                if IntInf.< (ord, oneI) then
                  MathError.raiseError (MathError.Domain, "Ell.logFf", "order must be >= 1")
                else if mulCtx ctx (w, base, ord) <> Inf then
                  MathError.raiseError (MathError.Domain, "Ell.logFf", "base does not annihilate at order")
                else ord
            | NONE => cardFf (dataCfg, e)
          val {factors = mFacs, ...} = FactorInt.factorInt mult
          val exactOrd = pointOrderFromMult (ctx, w, base, mFacs, mult)
        in
          if mulCtx ctx (w, p, exactOrd) <> Inf then NONE
          else
            let
              val {factors = ordFacs, ...} = FactorInt.factorInt exactOrd
              val f = #ff e
              fun ptKey pt =
                case pt of
                  Inf => "O"
                | Affine (x, y) =>
                    let fun vk v = String.concatWith "," (List.tabulate (Vector.length v, fn i => IntInf.toString (Vector.sub (v, i))))
                    in vk (FiniteField.toCoeffs (f, x)) ^ ":" ^ vk (FiniteField.toCoeffs (f, y)) end
              fun bsgsPrime (g : FiniteField.elt point, h : FiniteField.elt point,
                             prime : IntInf.int) : IntInf.int option =
                if h = Inf then SOME zeroI
                else if IntInf.<= (prime, IntInf.fromInt 20) then
                  let
                    fun go (k, cur) =
                      if IntInf.>= (k, prime) then NONE
                      else if cur = h then SOME k
                      else go (IntInf.+ (k, oneI), addCtx ctx (w, cur, g))
                  in
                    go (oneI, g)
                  end
                else
                  let
                    val (s0, _) = MathBits.sqrtInt prime
                    val m = IntInf.+ (s0, oneI)
                    val mInt = IntInf.toInt m
                    fun split [] = ([], []) | split [a] = ([a], [])
                      | split (a :: b :: t) = let val (l, r) = split t in (a :: l, b :: r) end
                    fun merge ([], ys) = ys | merge (xs0, []) = xs0
                      | merge (x :: xs0, y :: ys0) =
                          if #1 x <= #1 y then x :: merge (xs0, y :: ys0)
                          else y :: merge (x :: xs0, ys0)
                    fun sortT [] = [] | sortT [a] = [a]
                      | sortT xs = let val (l, r) = split xs in merge (sortT l, sortT r) end
                    fun babies (j, cur, acc) =
                      if j >= mInt then Vector.fromList (sortT acc)
                      else babies (j + 1, addCtx ctx (w, cur, g), (ptKey cur, IntInf.fromInt j) :: acc)
                    val tbl = babies (0, Inf, [])
                    fun findB (key, lo, hi) =
                      if lo > hi then NONE
                      else
                        let val mid = (lo + hi) div 2
                            val (mk, mv) = Vector.sub (tbl, mid)
                        in
                          case String.compare (key, mk) of
                            LESS => findB (key, lo, mid - 1)
                          | GREATER => findB (key, mid + 1, hi)
                          | EQUAL => SOME mv
                        end
                    val gmNeg = negCtx ctx (w, mulCtx ctx (w, g, m))
                    fun giants (i, cur) =
                      if IntInf.> (i, m) then NONE
                      else
                        case findB (ptKey cur, 0, Vector.length tbl - 1) of
                          SOME j =>
                            let val ans = IntInf.+ (IntInf.* (i, m), j)
                            in if IntInf.< (ans, prime) then SOME ans else NONE end
                        | NONE => giants (IntInf.+ (i, oneI), addCtx ctx (w, cur, gmNeg))
                  in
                    giants (zeroI, h)
                  end

              fun pohligPrime (prime : IntInf.int, exp : int) : IntInf.int option =
                let
                  val pe = powInf (prime, exp)
                  val cof = IntInf.quot (exactOrd, pe)
                  val g0 = mulCtx ctx (w, base, cof)
                  val h0 = mulCtx ctx (w, p, cof)
                  val gamma = mulCtx ctx (w, g0, powInf (prime, exp - 1))
                  val invG0 = negCtx ctx (w, g0)
                  fun step (k, curX, curPow, curH) =
                    if k >= exp then SOME curX
                    else
                      let
                        val hk = mulCtx ctx (w, curH, powInf (prime, exp - 1 - k))
                      in
                        case bsgsPrime (gamma, hk, prime) of
                          NONE => NONE
                        | SOME dk =>
                            let
                              val x' = IntInf.+ (curX, IntInf.* (dk, curPow))
                              val shift = mulCtx ctx (w, invG0, IntInf.* (dk, curPow))
                              val h' = addCtx ctx (w, curH, shift)
                            in
                              step (k + 1, x', IntInf.* (curPow, prime), h')
                            end
                      end
                in
                  step (0, zeroI, oneI, h0)
                end

              fun combine ([], curA, curM) = SOME curA
                | combine ((pr, ex) :: rest, curA, curM) =
                    case pohligPrime (pr, ex) of
                      NONE => NONE
                    | SOME x =>
                        let val pe = powInf (pr, ex) in
                          case crtPair (curA, curM, x, pe) of
                            SOME (a', m') => combine (rest, a', m')
                          | NONE => NONE
                        end
            in
              combine (ordFacs, zeroI, oneI)
            end
        end
    end

  fun groupFf (dataCfg : MathData.config, e : curve_ff)
        : {group : AbelianGroup.t, gens : FiniteField.elt point list} =
    let
      val f = #ff e
      val ctx = #ctx e
      val w = #model e
      val card = cardFf (dataCfg, e)
    in
      if card = oneI then
        {group = AbelianGroup.fromCyc [], gens = []}
      else
        let
          val qm1 = IntInf.- (FiniteField.order f, oneI)
          val {factors = cardFacs, ...} = FactorInt.factorInt card
          (* Determine Sylow p-subgroup Z/p^a x Z/p^b for each prime p | card *)
          fun sylowBasis (prime : IntInf.int, exp : int, rng0 : Random.gen)
                : (IntInf.int * FiniteField.elt point * IntInf.int * FiniteField.elt point option * Random.gen) =
            let
              val pe = powInf (prime, exp)
              val cof = IntInf.quot (card, pe)
              val singleFac = [(prime, exp)]
              fun pickPt rng =
                let val (pt, rng') = randomPointFf (e, rng)
                in (mulCtx ctx (w, pt, cof), rng') end
            in
              if exp = 1 orelse IntInf.rem (qm1, prime) <> zeroI then
                (* Cyclic Sylow subgroup of order p^exp *)
                let
                  fun findGen rng =
                    let
                      val (qPt, rng') = pickPt rng
                    in
                      if qPt = Inf then findGen rng'
                      else
                        let val ord = pointOrderFromMult (ctx, w, qPt, singleFac, pe)
                        in if ord = pe then (pe, qPt, oneI, NONE, rng') else findGen rng' end
                    end
                in
                  findGen rng0
                end
              else
                (* General Z/p^a x Z/p^b with a >= b, a + b = exp *)
                let
                  fun loop (g1, o1, g2Opt, o2, tries, rng) =
                    if IntInf.* (o1, o2) = pe then (o1, g1, o2, g2Opt, rng)
                    else if tries > 200 then (o1, g1, o2, g2Opt, rng)
                    else
                      let
                        val (qPt, rng') = pickPt rng
                        val oPt = pointOrderFromMult (ctx, w, qPt, singleFac, pe)
                      in
                        if oPt = oneI then loop (g1, o1, g2Opt, o2, tries + 1, rng')
                        else if oPt = pe then (pe, qPt, oneI, NONE, rng')
                        else if IntInf.> (oPt, o1) then
                          (* Swap larger order point into g1 and re-project old g1 *)
                          loop (qPt, oPt, NONE, oneI, tries + 1, rng')
                        else
                          (* Check independence of qPt from <g1> using discrete log of [oPt/p]qPt in <g1> *)
                          case logFf (dataCfg, e, qPt, g1, SOME o1) of
                            SOME _ => loop (g1, o1, g2Opt, o2, tries + 1, rng')
                          | NONE =>
                              (* Extract component orthogonal to <g1> *)
                              let
                                fun projectOut (pt, curOrd) =
                                  let
                                    val pStep = IntInf.quot (curOrd, prime)
                                    val ptTop = mulCtx ctx (w, pt, pStep)
                                  in
                                    case logFf (dataCfg, e, ptTop, g1, SOME o1) of
                                      NONE => (pt, curOrd)
                                    | SOME k =>
                                        (* ptTop = [k]g1, so k must be divisible by o1/prime; subtract [k * prime / curOrd] g1 *)
                                        let
                                          val shift = IntInf.quot (k, pStep)
                                          val pt' = subCtx ctx (w, pt, mulCtx ctx (w, g1, shift))
                                          val ord' = pointOrderFromMult (ctx, w, pt', singleFac, curOrd)
                                        in
                                          if ord' = oneI then (Inf, oneI)
                                          else projectOut (pt', ord')
                                        end
                                  end
                                val (qIndep, oIndep) = projectOut (qPt, oPt)
                              in
                                if IntInf.> (oIndep, o2) then
                                  loop (g1, o1, SOME qIndep, oIndep, tries + 1, rng')
                                else
                                  loop (g1, o1, g2Opt, o2, tries + 1, rng')
                              end
                      end
                in
                  loop (Inf, oneI, NONE, oneI, 0, rng0)
                end
            end

          val (_, sylows) =
            List.foldl (fn ((pr, ex), (rng, acc)) =>
              let val (o1, g1, o2, g2Opt, rng') = sylowBasis (pr, ex, rng)
              in (rng', (o1, g1, o2, g2Opt) :: acc) end)
              (Random.fromSeed 0w98765, []) cardFacs

          val n1 = List.foldl (fn ((o1, _, _, _), a) => IntInf.* (a, o1)) oneI sylows
          val n2 = List.foldl (fn ((_, _, o2, _), a) => IntInf.* (a, o2)) oneI sylows
          val gen1 = List.foldl (fn ((_, g1, _, _), a) => addCtx ctx (w, a, g1)) Inf sylows
          val gen2 = List.foldl (fn ((_, _, _, g2Opt), a) =>
            case g2Opt of NONE => a | SOME g2 => addCtx ctx (w, a, g2)) Inf sylows
        in
          if n2 = oneI then
            {group = AbelianGroup.fromCyc [n1], gens = [gen1]}
          else
            {group = AbelianGroup.fromCyc [n1, n2], gens = [gen1, gen2]}
        end
    end

  fun tatePairingFf (e : curve_ff, p : FiniteField.elt point,
                     q : FiniteField.elt point, m : IntInf.int) : FiniteField.elt =
    let
      val f = #ff e
      val ctx = #ctx e
      val w = #model e
    in
      if IntInf.< (m, oneI) then
        MathError.raiseError (MathError.Domain, "Ell.tatePairingFf", "m must be >= 1")
      else if not (isOnCurveCtx ctx (w, p)) orelse not (isOnCurveCtx ctx (w, q)) then
        MathError.raiseError (MathError.Domain, "Ell.tatePairingFf", "point not on curve")
      else if mulCtx ctx (w, p, m) <> Inf then
        MathError.raiseError (MathError.Domain, "Ell.tatePairingFf", "p must be m-torsion")
      else if m = oneI orelse p = Inf orelse q = Inf then FiniteField.one f
      else
        let
          val qOrd = FiniteField.order f
          val qm1 = IntInf.- (qOrd, oneI)
          val {g = gM, ...} = extGcdInf (m, qm1)
          val expRed = IntInf.quot (qm1, gM)
          fun tryEval (tries, rng) =
            if tries > 40 then
              (case millerEval (ctx, w, p, q, m) of
                 SOME v => FiniteField.pow (f, v, expRed)
               | NONE => FiniteField.one f)
            else
              let
                val (sPt, rng') = randomPointFf (e, rng)
                val qsPt = addCtx ctx (w, q, sPt)
              in
                if sPt = Inf orelse qsPt = Inf then tryEval (tries + 1, rng')
                else
                  case (millerEval (ctx, w, p, qsPt, m), millerEval (ctx, w, p, sPt, m)) of
                    (SOME v1, SOME v2) =>
                      let val raw = FiniteField.divF (f, v1, v2)
                      in FiniteField.pow (f, raw, expRed) end
                  | _ => tryEval (tries + 1, rng')
              end
        in
          tryEval (0, Random.fromSeed 0w31415)
        end
    end

  fun isSupersingularFf (e : curve_ff) : bool =
    let
      val f = #ff e
      val p = FiniteField.prime f
      val n = FiniteField.degree f
    in
      if p = twoI then FiniteField.isZero (#a1 (#model e))
      else if p = threeI then FiniteField.isZero (#b2 e)
      else if IntInf.<= (p, IntInf.fromInt 2000) then
        (* Hasse invariant: coeff of x^(p-1) in (x^3 + A x + B)^((p-1)/2) *)
        let
          val (aCoef, bCoef) =
            case toShortWeierstrassFf e of SOME ab => ab | NONE => (FiniteField.zero f, FiniteField.zero f)
          val ctx = #ctx e
          val r = #ring ctx
          val pInt = IntInf.toInt p
          val fCurve = PolyCtx.normalize r (Vector.fromList [bCoef, aCoef, FiniteField.zero f, FiniteField.one f])
          fun truncMul (a, b) =
            let
              val prod = PolyCtx.mul r (a, b)
              val len = Int.min (pInt, Vector.length prod)
            in
              PolyCtx.normalize r (Vector.tabulate (len, fn i => Vector.sub (prod, i)))
            end
          fun powTrunc (base, k) =
            let
              fun go (b0, m, acc) =
                if m = 0 then acc
                else
                  let val acc' = if m mod 2 = 1 then truncMul (acc, b0) else acc
                  in if m = 1 then acc' else go (truncMul (b0, b0), m div 2, acc') end
            in
              go (base, k, PolyCtx.normalize r (Vector.fromList [FiniteField.one f]))
            end
          val res = powTrunc (fCurve, (pInt - 1) div 2)
          val hp = if Vector.length res >= pInt then Vector.sub (res, pInt - 1) else FiniteField.zero f
        in
          FiniteField.isZero hp
        end
      else if n = 1 then
        (* Quick rejection via [p+1]P <> Inf; fallback to exact trace *)
        let
          val ctx = #ctx e
          val w = #model e
          val pp1 = IntInf.+ (p, oneI)
          fun quickTest (tries, rng) =
            if tries >= 4 then true
            else
              let val (pt, rng') = randomPointFf (e, rng)
              in
                if pt = Inf then quickTest (tries + 1, rng')
                else if mulCtx ctx (w, pt, pp1) <> Inf then false
                else quickTest (tries + 1, rng')
              end
        in
          if not (quickTest (0, Random.fromSeed 0w7777)) then false
          else IntInf.rem (traceFf (MathData.defaultConfig, e), p) = zeroI
        end
      else
        IntInf.rem (traceFf (MathData.defaultConfig, e), p) = zeroI
    end

  fun supersingularJ (p : IntInf.int) : FiniteField.field * FiniteField.elt =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Ell.supersingularJ", "p must be prime")
    else
      let
        val f2 = FiniteField.init (p, 2)
      in
        if p = twoI orelse p = threeI then (f2, FiniteField.zero f2)
        else if IntInf.rem (p, fourI) = threeI then (f2, FiniteField.ofInt (f2, IntInf.fromInt 1728))
        else if IntInf.rem (p, threeI) = twoI then (f2, FiniteField.zero f2)
        else
          (* p = 1 mod 12: Broker's algorithm *)
          let
            fun findQ q =
              if IntInf.rem (q, fourI) = threeI andalso ArithFn.kronecker (IntInf.~ q, p) = ~1 then q
              else findQ (Prime.nextPrime (IntInf.+ (q, oneI)))
            val q0 = findQ (IntInf.fromInt 7)
            val hPoly = SpecialPoly.hilbertClassPoly {disc = IntInf.~ q0, inv = SpecialPoly.InvJ}
            val fctx = FiniteField.finiteFieldCtx f2
            val rCtx = #ring (#field fctx)
            val hMod = PolyCtx.normalize rCtx (Vector.map (fn c => FiniteField.ofInt (f2, c)) (IntPoly.toCoeffs hPoly))
            val rts = PolyCtx.rootsFiniteField fctx hMod
          in
            case rts of
              (j, _) :: _ => (f2, j)
            | [] => MathError.raiseError (MathError.Unsupported, "Ell.supersingularJ", "no root found")
          end
      end

  fun ap (e : curve_q, p : IntInf.int) : IntInf.int =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Ell.ap", "p must be prime")
    else
      let
        val (lr, isSplit) = localRedDetailed (e, p)
        val fp = #condExp lr
      in
        if fp >= 2 then zeroI
        else if fp = 1 then (if isSplit then oneI else IntInf.fromInt (~1))
        else
          let
            val wMin = changeCurveCtx ratCtx (#model e, #change lr)
            val ff = FiniteField.init (p, 1)
            val wFf = {
              a1 = FiniteField.ofInt (ff, ratModP ("Ell.ap", #a1 wMin, p)),
              a2 = FiniteField.ofInt (ff, ratModP ("Ell.ap", #a2 wMin, p)),
              a3 = FiniteField.ofInt (ff, ratModP ("Ell.ap", #a3 wMin, p)),
              a4 = FiniteField.ofInt (ff, ratModP ("Ell.ap", #a4 wMin, p)),
              a6 = FiniteField.ofInt (ff, ratModP ("Ell.ap", #a6 wMin, p))
            }
            val eFf = initFf (ff, wFf)
          in
            traceFf (MathData.defaultConfig, eFf)
          end
      end

  fun ak (e : curve_q, n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zeroI) then zeroI
    else if n = oneI then oneI
    else
      let
        val {factors, ...} = FactorInt.factorInt n
        val gr = globalRed e
        val cond = #conductor gr
        fun primePowerTerm (p : IntInf.int, k : int) : IntInf.int =
          let
            val apVal = ap (e, p)
            val isBad = IntInf.rem (cond, p) = zeroI
          in
            if isBad then powInf (apVal, k)
            else
              let
                fun recLoop (i, prev2, prev1) =
                  if i > k then prev1
                  else
                    let val cur = IntInf.- (IntInf.* (apVal, prev1), IntInf.* (p, prev2))
                    in recLoop (i + 1, prev1, cur) end
              in
                if k = 1 then apVal else recLoop (2, oneI, apVal)
              end
          end
      in
        List.foldl (fn ((p, k), acc) => IntInf.* (acc, primePowerTerm (p, k))) oneI factors
      end

  fun an (e : curve_q, maxN : int) : IntInf.int vector =
    if maxN < 0 then
      MathError.raiseError (MathError.Domain, "Ell.an", "maxN must be >= 0")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val gr = globalRed e
        val cond = #conductor gr
        val arr = Array.array (maxN + 1, oneI)
        val primes = Prime.primesInRange (twoI, IntInf.fromInt maxN)
        val () = Vector.app (fn p =>
          let
            val pInt = IntInf.toInt p
            val apVal = ap (e, p)
            val isBad = IntInf.rem (cond, p) = zeroI
            fun fillPow (pk, prev2, prev1) =
              if pk > maxN then ()
              else
                let
                  val cur =
                    if pk = pInt then apVal
                    else if isBad then IntInf.* (apVal, prev1)
                    else IntInf.- (IntInf.* (apVal, prev1), IntInf.* (p, prev2))
                  fun multCo (m, mult) =
                    if m > maxN then ()
                    else
                      (if mult mod pInt <> 0 then
                         Array.update (arr, m, IntInf.* (Array.sub (arr, mult), cur))
                       else ();
                       multCo (m + pk, mult + 1))
                in
                  Array.update (arr, pk, cur);
                  multCo (pk * 2, 2);
                  if pk <= maxN div pInt then fillPow (pk * pInt, prev1, cur) else ()
                end
          in
            fillPow (pInt, oneI, oneI)
          end) primes
      in
        Vector.tabulate (maxN, fn i => Array.sub (arr, i + 1))
      end

  (* ---- Section 4: Torsion, Divisibility, Non-Singular Multiple, Isomorphism, CM, Isogeny Class ---- *)

  fun ratRootsOfRatPoly (p : RatPoly.t) : Rational.t list =
    if RatPoly.degree p <= 0 then []
    else
      let
        val (ip, _) = RatPoly.clearDenom p
        val (_, facs) = PolyFactor.factorIntPoly ip
      in
        List.mapPartial (fn (fac, _) =>
          if IntPoly.degree fac = 1 then
            SOME (Rational.make (IntInf.~ (IntPoly.coeff (fac, 0)), IntPoly.coeff (fac, 1)))
          else NONE) facs
      end

  fun isDivisible (e : curve_q, pt : Rational.t point, n : int) : Rational.t point option =
    if n = 0 then (if pt = Inf then SOME Inf else NONE)
    else if not (isOnCurveCtx ratCtx (#model e, pt)) then
      MathError.raiseError (MathError.Domain, "Ell.isDivisible", "point not on curve")
    else if n < 0 then isDivisible (e, negCtx ratCtx (#model e, pt), ~n)
    else if n = 1 then SOME pt
    else
      let
        val w = #model e
        val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
        val primeList =
          List.concat (List.map (fn (p, k) => List.tabulate (k, fn _ => IntInf.toInt p)) factors)
        fun divPrime (target : Rational.t point, ell : int) : Rational.t point list =
          case target of
            Inf =>
              if ell = 2 then
                let
                  val b2 = #b2 e and b4 = #b4 e and b6 = #b6 e
                  val poly = RatPoly.fromCoeffs (Vector.fromList
                    [b6, Rational.* (Rational.fromInt 2, b4), b2, Rational.fromInt 4])
                  val xs = ratRootsOfRatPoly poly
                in
                  List.concat (List.map (fn x =>
                    List.map (fn y => Affine (x, y)) (ordinateQ (e, x))) xs)
                end
              else
                let
                  val dPol = divPolCtx ratCtx (w, ell)
                  val xs = ratRootsOfRatPoly (RatPoly.fromCoeffs dPol)
                  val pts =
                    List.concat (List.map (fn x =>
                      List.mapPartial (fn y =>
                        let val q = Affine (x, y)
                        in if mulCtx ratCtx (w, q, IntInf.fromInt ell) = Inf then SOME q else NONE end)
                        (ordinateQ (e, x))) xs)
                in
                  Inf :: pts
                end
          | Affine (x0, _) =>
              let
                val (phiN, psi2N) = xnCtx ratCtx (w, ell)
                val eqPoly = RatPoly.sub (RatPoly.fromCoeffs phiN,
                                          RatPoly.scale (x0, RatPoly.fromCoeffs psi2N))
                val xs = ratRootsOfRatPoly eqPoly
              in
                List.concat (List.map (fn x =>
                  List.mapPartial (fn y =>
                    let val q = Affine (x, y)
                    in if mulCtx ratCtx (w, q, IntInf.fromInt ell) = target then SOME q else NONE end)
                    (ordinateQ (e, x))) xs)
              end
        fun solveRec (curTarget, []) = SOME curTarget
          | solveRec (curTarget, ell :: rest) =
              let
                fun tryCands [] = NONE
                  | tryCands (c :: cs) =
                      case solveRec (c, rest) of
                        SOME ans => SOME ans
                      | NONE => tryCands cs
              in
                tryCands (divPrime (curTarget, ell))
              end
      in
        solveRec (pt, List.rev primeList)
      end

  fun torsQ (e : curve_q) : {group : AbelianGroup.t, gens : Rational.t point list} =
    let
      val (eMin, chMin) = minimalModel e
      val wMin = #model eMin
      val discMin = Rational.num (#disc eMin)

      (* Bound |E(Q)_tors| via good reduction mod primes p >= 3 *)
      fun collectBound (p, count, gAcc) =
        if count >= 4 then gAcc
        else if IntInf.rem (discMin, p) = zeroI then
          collectBound (Prime.nextPrime (IntInf.+ (p, oneI)), count, gAcc)
        else
          let
            val ff = FiniteField.init (p, 1)
            val wFf = {
              a1 = FiniteField.ofInt (ff, ratModP ("Ell.torsQ", #a1 wMin, p)),
              a2 = FiniteField.ofInt (ff, ratModP ("Ell.torsQ", #a2 wMin, p)),
              a3 = FiniteField.ofInt (ff, ratModP ("Ell.torsQ", #a3 wMin, p)),
              a4 = FiniteField.ofInt (ff, ratModP ("Ell.torsQ", #a4 wMin, p)),
              a6 = FiniteField.ofInt (ff, ratModP ("Ell.torsQ", #a6 wMin, p))
            }
            val c = cardFf (MathData.defaultConfig, initFf (ff, wFf))
            val g' = if gAcc = zeroI then c else FactorInt.gcd (gAcc, c)
          in
            collectBound (Prime.nextPrime (IntInf.+ (p, oneI)), count + 1, g')
          end
      val bound = collectBound (threeI, 0, zeroI)

      (* 2-torsion points on eMin *)
      val b2 = #b2 eMin and b4 = #b4 eMin and b6 = #b6 eMin
      val poly2 = RatPoly.fromCoeffs (Vector.fromList
        [b6, Rational.* (Rational.fromInt 2, b4), b2, Rational.fromInt 4])
      val pts2 =
        List.concat (List.map (fn x =>
          List.map (fn y => Affine (x, y)) (ordinateQ (eMin, x)))
          (ratRootsOfRatPoly poly2))

      (* 2-Sylow subgroup via halving *)
      val (sylow2Ord, sylow2Gens, twoComp2) =
        case pts2 of
          [] => (1, [], NONE)
        | [p2] =>
            (case isDivisible (eMin, p2, 2) of
               NONE => (2, [p2], NONE)
             | SOME p4 =>
                 (case isDivisible (eMin, p4, 2) of
                    NONE => (4, [p4], NONE)
                  | SOME p8 => (8, [p8], NONE)))
        | p2a :: p2b :: _ =>
            (* Z/2 x Z/2k (k in {1, 2, 4}): at most one 2-torsion point is divisible by 2 *)
            let
              val p2c = addCtx ratCtx (wMin, p2a, p2b)
              fun maxLift pt =
                case isDivisible (eMin, pt, 2) of
                  NONE => (2, pt)
                | SOME p4 =>
                    (case isDivisible (eMin, p4, 2) of
                       NONE => (4, p4)
                     | SOME p8 => (8, p8))
              val (oa, ga) = maxLift p2a
              val (ob, gb) = maxLift p2b
              val (oc, gc) = maxLift p2c
            in
              if oa >= ob andalso oa >= oc then (2 * oa, [ga], SOME p2b)
              else if ob >= oa andalso ob >= oc then (2 * ob, [gb], SOME p2a)
              else (2 * oc, [gc], SOME p2a)
            end

      fun oddPrimeTors (ell : int) : int * Rational.t point list =
        if IntInf.rem (bound, IntInf.fromInt ell) <> zeroI then (1, [])
        else
          let
            val dPol = divPolCtx ratCtx (wMin, ell)
            val xs = ratRootsOfRatPoly (RatPoly.fromCoeffs dPol)
            val pts =
              List.concat (List.map (fn x =>
                List.mapPartial (fn y =>
                  let val pt = Affine (x, y)
                  in if mulCtx ratCtx (wMin, pt, IntInf.fromInt ell) = Inf then SOME pt else NONE end)
                  (ordinateQ (eMin, x))) xs)
          in
            case pts of
              [] => (1, [])
            | pEll :: _ =>
                if ell = 3 andalso IntInf.rem (bound, nineI) = zeroI then
                  (case isDivisible (eMin, pEll, 3) of
                     SOME p9 => (9, [p9])
                   | NONE => (3, [pEll]))
                else (ell, [pEll])
          end

      val (o3, g3) = oddPrimeTors 3
      val (o5, g5) = oddPrimeTors 5
      val (o7, g7) = oddPrimeTors 7

      val oddGens = g3 @ g5 @ g7
      val sylow2Main = case sylow2Gens of x :: _ => [x] | [] => []
      val cyc1List = sylow2Main @ oddGens
      val cyc1Gen = List.foldl (fn (pt, acc) => addCtx ratCtx (wMin, acc, pt)) Inf cyc1List
      val d1 =
        (case twoComp2 of NONE => sylow2Ord | SOME _ => sylow2Ord div 2) * o3 * o5 * o7
      fun mapBack pt = changePointInvCtx ratCtx (pt, chMin)
    in
      case twoComp2 of
        SOME g2 =>
          {group = AbelianGroup.fromCyc [IntInf.fromInt d1, twoI],
           gens = [mapBack cyc1Gen, mapBack g2]}
      | NONE =>
          if d1 <= 1 then {group = AbelianGroup.fromCyc [], gens = []}
          else {group = AbelianGroup.fromCyc [IntInf.fromInt d1], gens = [mapBack cyc1Gen]}
    end

  fun orderQ (e : curve_q, p : Rational.t point) : int option =
    if not (isOnCurveCtx ratCtx (#model e, p)) then
      MathError.raiseError (MathError.Domain, "Ell.orderQ", "point not on curve")
    else if p = Inf then SOME 1
    else
      let
        val (eInt, chInt) = integralModel e
        val pInt = changePointCtx ratCtx (p, chInt)
        val wInt = #model eInt
        val r4 = Rational.fromInt 4
        val r8 = Rational.fromInt 8
        fun isTorsCoord Inf = true
          | isTorsCoord (Affine (x, y)) =
              Rational.isInt (Rational.* (r4, x)) andalso Rational.isInt (Rational.* (r8, y))
        fun checkOrd (k, cur) =
          if k > 12 then NONE
          else if cur = Inf then SOME k
          else if not (isTorsCoord cur) then NONE
          else checkOrd (k + 1, addCtx ratCtx (wInt, cur, pInt))
      in
        if not (isTorsCoord pInt) then NONE else checkOrd (1, pInt)
      end

  fun nonSingularMultiple (e : curve_q, p : Rational.t point, pPrime : IntInf.int) : int =
    if IntInf.< (pPrime, twoI) orelse not (Prime.isPrime pPrime) then
      MathError.raiseError (MathError.NotPrime, "Ell.nonSingularMultiple", "pPrime must be prime")
    else if not (isOnCurveCtx ratCtx (#model e, p)) then
      MathError.raiseError (MathError.Domain, "Ell.nonSingularMultiple", "point not on curve")
    else
      let
        val lr = localRed (e, pPrime)
        val wMin = changeCurveCtx ratCtx (#model e, #change lr)
        val pMin = changePointCtx ratCtx (p, #change lr)
        fun isGoodModP Inf = true
          | isGoodModP (Affine (x, y)) =
              (case valRat (x, pPrime) of
                 SOME vx =>
                   if vx < 0 then true
                   else
                     (case valRat (y, pPrime) of
                        SOME vy =>
                          if vy < 0 then true
                          else
                            let
                              val xm = ratModP ("Ell.nonSingularMultiple", x, pPrime)
                              val ym = ratModP ("Ell.nonSingularMultiple", y, pPrime)
                              val a1m = ratModP ("Ell.nonSingularMultiple", #a1 wMin, pPrime)
                              val a2m = ratModP ("Ell.nonSingularMultiple", #a2 wMin, pPrime)
                              val a3m = ratModP ("Ell.nonSingularMultiple", #a3 wMin, pPrime)
                              val a4m = ratModP ("Ell.nonSingularMultiple", #a4 wMin, pPrime)
                              val dy = modPos (IntInf.+ (IntInf.* (twoI, ym),
                                                         IntInf.+ (IntInf.* (a1m, xm), a3m)), pPrime)
                              val dx = modPos (IntInf.- (IntInf.+ (IntInf.* (threeI, IntInf.* (xm, xm)),
                                                                   IntInf.+ (IntInf.* (twoI, IntInf.* (a2m, xm)), a4m)),
                                                         IntInf.* (a1m, ym)), pPrime)
                            in
                              dy <> zeroI orelse dx <> zeroI
                            end
                      | NONE =>
                          let
                            val xm = ratModP ("Ell.nonSingularMultiple", x, pPrime)
                            val a1m = ratModP ("Ell.nonSingularMultiple", #a1 wMin, pPrime)
                            val a2m = ratModP ("Ell.nonSingularMultiple", #a2 wMin, pPrime)
                            val a3m = ratModP ("Ell.nonSingularMultiple", #a3 wMin, pPrime)
                            val a4m = ratModP ("Ell.nonSingularMultiple", #a4 wMin, pPrime)
                            val dy = modPos (IntInf.+ (IntInf.* (a1m, xm), a3m), pPrime)
                            val dx = modPos (IntInf.+ (IntInf.* (threeI, IntInf.* (xm, xm)),
                                                       IntInf.+ (IntInf.* (twoI, IntInf.* (a2m, xm)), a4m)), pPrime)
                          in
                            dy <> zeroI orelse dx <> zeroI
                          end)
               | NONE =>
                   (case valRat (y, pPrime) of
                      SOME vy =>
                        if vy < 0 then true
                        else
                          let
                            val ym = ratModP ("Ell.nonSingularMultiple", y, pPrime)
                            val a1m = ratModP ("Ell.nonSingularMultiple", #a1 wMin, pPrime)
                            val a3m = ratModP ("Ell.nonSingularMultiple", #a3 wMin, pPrime)
                            val a4m = ratModP ("Ell.nonSingularMultiple", #a4 wMin, pPrime)
                            val dy = modPos (IntInf.+ (IntInf.* (twoI, ym), a3m), pPrime)
                            val dx = modPos (IntInf.- (a4m, IntInf.* (a1m, ym)), pPrime)
                          in
                            dy <> zeroI orelse dx <> zeroI
                          end
                    | NONE =>
                        let
                          val a3m = ratModP ("Ell.nonSingularMultiple", #a3 wMin, pPrime)
                          val a4m = ratModP ("Ell.nonSingularMultiple", #a4 wMin, pPrime)
                        in
                          a3m <> zeroI orelse a4m <> zeroI
                        end))
        fun search (m, cur) =
          if isGoodModP cur then m
          else if m > 10000 then m
          else search (m + 1, addCtx ratCtx (wMin, cur, pMin))
      in
        search (1, pMin)
      end

  fun isIsomQ (e1 : curve_q, e2 : curve_q) : Rational.t change option =
    if #j e1 <> #j e2 then NONE
    else
      let
        val c4_1 = #c4 e1 and c6_1 = #c6 e1
        val c4_2 = #c4 e2 and c6_2 = #c6 e2
        val uOpt =
          if Rational.isZero c4_1 then
            if not (Rational.isZero c4_2) then NONE
            else
              let val q = Rational./ (c6_1, c6_2)
              in
                case (MathBits.isPower (Rational.num q, SOME 6),
                      MathBits.isPower (Rational.den q, SOME 6)) of
                  (SOME (_, sn), SOME (_, sd)) => SOME (Rational.make (sn, sd))
                | _ => NONE
              end
          else if Rational.isZero c6_1 then
            if not (Rational.isZero c6_2) then NONE
            else
              let val q = Rational./ (c4_1, c4_2)
              in
                if Rational.sign q <= 0 then NONE
                else
                  case (MathBits.isPower (Rational.num q, SOME 4),
                        MathBits.isPower (Rational.den q, SOME 4)) of
                    (SOME (_, sn), SOME (_, sd)) => SOME (Rational.make (sn, sd))
                  | _ => NONE
              end
          else
            let
              val u2 = Rational./ (Rational.* (c6_1, c4_2), Rational.* (c4_1, c6_2))
            in
              if Rational.sign u2 <= 0 then NONE
              else
                case (MathBits.isSquare (Rational.num u2),
                      MathBits.isSquare (Rational.den u2)) of
                  (SOME sn, SOME sd) => SOME (Rational.make (sn, sd))
                | _ => NONE
            end
      in
        case uOpt of
          NONE => NONE
        | SOME u =>
            let
              val ch = changeBetween (#model e1, #model e2, u)
              val wTest = changeCurveCtx ratCtx (#model e1, ch)
            in
              if wTest = #model e2 then SOME ch
              else
                let
                  val chNeg = changeBetween (#model e1, #model e2, Rational.~ u)
                  val wTest2 = changeCurveCtx ratCtx (#model e1, chNeg)
                in
                  if wTest2 = #model e2 then SOME chNeg else NONE
                end
            end
      end

  fun isCmQ (e : curve_q) : IntInf.int option =
    let
      val j = #j e
      fun pow3 n = IntInf.* (n, IntInf.* (n, n))
      val cmTable = [
        (Rational.zero, IntInf.fromInt (~3)),
        (Rational.fromInt 1728, IntInf.fromInt (~4)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt (~15))), IntInf.fromInt (~7)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt 20)), IntInf.fromInt (~8)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt (~32))), IntInf.fromInt (~11)),
        (Rational.fromIntInf (IntInf.* (twoI, pow3 (IntInf.fromInt 30))), IntInf.fromInt (~12)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt 66)), IntInf.fromInt (~16)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt (~96))), IntInf.fromInt (~19)),
        (Rational.fromIntInf (IntInf.* (IntInf.fromInt (~3), pow3 (IntInf.fromInt 160))), IntInf.fromInt (~27)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt 255)), IntInf.fromInt (~28)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt (~960))), IntInf.fromInt (~43)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt (~5280))), IntInf.fromInt (~67)),
        (Rational.fromIntInf (pow3 (IntInf.fromInt (~640320))), IntInf.fromInt (~163))
      ]
    in
      case List.find (fn (jc, _) => j = jc) cmTable of
        SOME (_, d) => SOME d
      | NONE => NONE
    end

  fun isogenyGraphQ (e : curve_q) : curve_q list * (int * int * int) list =
    let
      val (e0, _) = minimalModel e
      val cond = #conductor (globalRed e0)
      (* Good primes filter: if E has an ell-isogeny over Q, a_p^2 - 4 p is a square mod ell for every good p *)
      val goodPrimes =
        let
          fun gather (p, acc) =
            if List.length acc >= 6 then List.rev acc
            else if IntInf.rem (cond, p) = zeroI then gather (Prime.nextPrime (IntInf.+ (p, oneI)), acc)
            else gather (Prime.nextPrime (IntInf.+ (p, oneI)), (p, ap (e0, p)) :: acc)
        in
          gather (threeI, [])
        end
      fun hasPossibleIsog (ell : int) : bool =
        let val ellInf = IntInf.fromInt ell in
          List.all (fn (p, apVal) =>
            let val d = IntInf.- (IntInf.* (apVal, apVal), IntInf.* (fourI, p))
            in ArithFn.kronecker (d, ellInf) <> ~1 end) goodPrimes
        end

      val candidatePrimes =
        case isCmQ e0 of
          NONE => [2, 3, 5, 7, 11, 13, 17, 37]
        | SOME d =>
            let val absD = IntInf.toInt (IntInf.abs d) in
              sortUniqueInts (2 :: 3 :: (if absD > 3 andalso Prime.isPrime (IntInf.fromInt absD) then [absD] else []))
            end

      fun primeIsogenies (cur : curve_q, ell : int) : curve_q list =
        if not (hasPossibleIsog ell) then []
        else if ell = 2 then
          let
            val poly = RatPoly.fromCoeffs (Vector.fromList
              [#b6 cur, Rational.* (Rational.fromInt 2, #b4 cur), #b2 cur, Rational.fromInt 4])
            val rts = ratRootsOfRatPoly poly
          in
            List.map (fn x =>
              let
                val kPoly = RatPoly.toCoeffs (RatPoly.fromCoeffs (Vector.fromList [Rational.~ x, Rational.one]))
                val iso = isogenyCtx ratCtx (#model cur, kPoly)
              in
                #1 (minimalModel (initQ {model = #target iso, prec = #prec cur}))
              end) rts
          end
        else if ell = 3 then
          let
            val dPol = divPolCtx ratCtx (#model cur, 3)
            val rts = ratRootsOfRatPoly (RatPoly.fromCoeffs dPol)
          in
            List.map (fn x =>
              let
                val kPoly = RatPoly.toCoeffs (RatPoly.fromCoeffs (Vector.fromList [Rational.~ x, Rational.one]))
                val iso = isogenyCtx ratCtx (#model cur, kPoly)
              in
                #1 (minimalModel (initQ {model = #target iso, prec = #prec cur}))
              end) rts
          end
        else if ell = 5 orelse ell = 7 then
          let
            val dPol = divPolCtx ratCtx (#model cur, ell)
            val (ip, _) = RatPoly.clearDenom (RatPoly.fromCoeffs dPol)
            val (_, facs) = PolyFactor.factorIntPoly ip
            val targetDeg = (ell - 1) div 2
            val deg1 = List.mapPartial (fn (fac, _) =>
              if IntPoly.degree fac = 1 then SOME (RatPoly.makeMonic (RatPoly.fromIntPoly fac)) else NONE) facs
            val deg2 = List.mapPartial (fn (fac, _) =>
              if IntPoly.degree fac = 2 then SOME (RatPoly.makeMonic (RatPoly.fromIntPoly fac)) else NONE) facs
            val deg3 = List.mapPartial (fn (fac, _) =>
              if IntPoly.degree fac = 3 then SOME (RatPoly.makeMonic (RatPoly.fromIntPoly fac)) else NONE) facs
            val candPolys =
              if targetDeg = 2 then
                let
                  fun pairs [] = []
                    | pairs (x :: xs) = List.map (fn y => RatPoly.mul (x, y)) xs @ pairs xs
                in
                  deg2 @ pairs deg1
                end
              else
                let
                  fun pairs12 (xs, ys) =
                    List.concat (List.map (fn x => List.map (fn y => RatPoly.mul (x, y)) ys) xs)
                  fun triples [] = []
                    | triples (x :: xs) =
                        let
                          fun p2 [] = []
                            | p2 (y :: ys) = List.map (fn z => RatPoly.mul (x, RatPoly.mul (y, z))) ys @ p2 ys
                        in
                          p2 xs @ triples xs
                        end
                in
                  deg3 @ pairs12 (deg1, deg2) @ triples deg1
                end
            fun testCand (kPoly : RatPoly.t) : curve_q option =
              let
                val iso = isogenyCtx ratCtx (#model cur, RatPoly.toCoeffs kPoly)
                val tgt = #1 (minimalModel (initQ {model = #target iso, prec = #prec cur}))
              in
                if #conductor (globalRed tgt) = cond then SOME tgt else NONE
              end
              handle MathError.Error _ => NONE
          in
            List.mapPartial testCand candPolys
          end
        else
          (* For ell >= 11: check modular polynomial Phi_ell(X, j) for rational roots j',
             or CM twist E^(-ell) when isCmQ = SOME(-ell) *)
          let
            val cmHit =
              case isCmQ cur of
                SOME d => if IntInf.abs d = IntInf.fromInt ell then [#1 (minimalModel (twist (cur, ~ (IntInf.fromInt ell))))] else []
              | NONE => []
          in
            if not (List.null cmHit) then cmHit
            else if ell = 11 orelse ell = 13 then
              let
                val phi = modularEqn (MathData.defaultConfig, ell)
                val j = #j cur
                fun evalY ip =
                  let
                    val d = IntPoly.degree ip
                    fun go (k, acc) =
                      if k < 0 then acc
                      else go (k - 1, Rational.+ (Rational.* (acc, j), Rational.fromIntInf (IntPoly.coeff (ip, k))))
                  in
                    if d < 0 then Rational.zero else go (d, Rational.zero)
                  end
                val phiX = RatPoly.fromCoeffs (Vector.map evalY phi)
                val jRoots = ratRootsOfRatPoly phiX
                (* For ell = 11, 13, each non-CM j' corresponds to a unique twist with conductor = cond! *)
                fun findTwist j' =
                  let
                    val eBase = initQ {model = fromJCtx ratCtx j', prec = #prec cur}
                    val tMin = minimalTwist eBase
                    val eTw = #1 (minimalModel (twist (eBase, tMin)))
                  in
                    if #conductor (globalRed eTw) = cond then SOME eTw
                    else
                      let val eTwNeg = #1 (minimalModel (twist (eTw, IntInf.fromInt (~1))))
                      in if #conductor (globalRed eTwNeg) = cond then SOME eTwNeg else NONE end
                  end
              in
                List.mapPartial findTwist jRoots
              end
            else
              (* ell = 17 or 37: exact sporadic X_0(17) and X_0(37) j-invariants *)
              let
                val j = #j cur
                fun p3 n = IntInf.* (n, IntInf.* (n, n))
                val j17a = Rational.make (IntInf.* (IntInf.fromInt (~17), p3 (IntInf.fromInt 373)), powInf (twoI, 17))
                val j17b = Rational.make (IntInf.* (IntInf.fromInt (~289), p3 (IntInf.fromInt 101)), twoI)
                val j37a = Rational.fromIntInf (IntInf.* (IntInf.fromInt (~7), p3 (IntInf.fromInt 11)))
                val j37b = Rational.fromIntInf (IntInf.* (IntInf.fromInt (~7), IntInf.* (p3 (IntInf.fromInt 137), p3 (IntInf.fromInt 2083))))
                val targets =
                  if ell = 17 then
                    if j = j17a then [j17b] else if j = j17b then [j17a] else []
                  else if ell = 37 then
                    if j = j37a then [j37b] else if j = j37b then [j37a] else []
                  else []
              in
                List.mapPartial (fn j' =>
                  let
                    val eBase = initQ {model = fromJCtx ratCtx j', prec = #prec cur}
                    val eTw = #1 (minimalModel (twist (eBase, minimalTwist eBase)))
                  in
                    if #conductor (globalRed eTw) = cond then SOME eTw else NONE
                  end) targets
              end
          end

      fun indexOfCurve (curves : curve_q list, tgt : curve_q) : int option =
        let
          fun go (_, []) = NONE
            | go (i, c :: cs) =
                if Option.isSome (isIsomQ (c, tgt)) then SOME i
                else go (i + 1, cs)
        in
          go (0, curves)
        end

      fun bfs (queue : int list, curves : curve_q list, edges : (int * int * int) list) =
        case queue of
          [] => (curves, List.rev edges)
        | idx :: rest =>
            let
              val cur = List.nth (curves, idx)
              val neighbors =
                List.concat (List.map (fn ell =>
                  List.map (fn tgt => (ell, tgt)) (primeIsogenies (cur, ell))) candidatePrimes)
              fun addNeigh ((ell, tgt), (qAcc, cAcc, eAcc)) =
                case indexOfCurve (cAcc, tgt) of
                  SOME jIdx =>
                    let
                      val hasEdge = List.exists (fn (a, b, d) =>
                        (a = idx andalso b = jIdx andalso d = ell) orelse
                        (a = jIdx andalso b = idx andalso d = ell)) eAcc
                    in
                      if hasEdge orelse idx = jIdx then (qAcc, cAcc, eAcc)
                      else (qAcc, cAcc, (idx, jIdx, ell) :: eAcc)
                    end
                | NONE =>
                    let
                      val newIdx = List.length cAcc
                    in
                      (qAcc @ [newIdx], cAcc @ [tgt], (idx, newIdx, ell) :: eAcc)
                    end
              val (q', c', e') = List.foldl addNeigh (rest, curves, edges) neighbors
            in
              bfs (q', c', e')
            end
    in
      bfs ([0], [e0], [])
    end

  fun isotreeQ (e : curve_q) : {curves : curve_q list, edges : (int * int * int) list} =
    let val (cs, es) = isogenyGraphQ e
    in {curves = cs, edges = es} end

  fun isomatQ (e : curve_q) : {curves : curve_q list, degrees : IntMat.t} =
    let
      val (cs, es) = isogenyGraphQ e
      val m = List.length cs
      val mat = Array.tabulate (m, fn i => Array.tabulate (m, fn j => if i = j then oneI else zeroI))
      val () = List.app (fn (u, v, d) =>
        let val dInf = IntInf.fromInt d in
          Array.update (Array.sub (mat, u), v, dInf);
          Array.update (Array.sub (mat, v), u, dInf)
        end) es
      (* BFS shortest multiplicative path for composite cyclic isogeny degrees *)
      fun fillFrom src =
        let
          val q = ref [src]
          fun step () =
            case !q of
              [] => ()
            | u :: rest =>
                let
                  val () = q := rest
                  val du = Array.sub (Array.sub (mat, src), u)
                  val () = List.app (fn (a, b, d) =>
                    let
                      val vOpt = if a = u then SOME b else if b = u then SOME a else NONE
                    in
                      case vOpt of
                        NONE => ()
                      | SOME v =>
                          if Array.sub (Array.sub (mat, src), v) = zeroI then
                            (Array.update (Array.sub (mat, src), v, IntInf.* (du, IntInf.fromInt d));
                             q := !q @ [v])
                          else ()
                    end) es
                in
                  step ()
                end
        in
          step ()
        end
      val () = ignore (List.tabulate (m, fillFrom))
      val rows = Vector.tabulate (m, fn i => Array.vector (Array.sub (mat, i)))
    in
      {curves = cs, degrees = IntMat.fromRows rows}
    end

  (* ---- Section 5: Number-Field Curves E / K ---- *)

  fun initNf (k : Nf.t, w : Nf.elt weierstrass) : curve_nf =
    let
      val ctx = Nf.fieldCtx k
      val inv = invariantsCtx ctx w
    in
      {nf = k, ctx = ctx, model = w,
       b2 = #b2 inv, b4 = #b4 inv, b6 = #b6 inv, b8 = #b8 inv,
       c4 = #c4 inv, c6 = #c6 inv, disc = #disc inv, j = #j inv}
    end

  fun localRedNf (e : curve_nf, pr : Nf.prime_ideal)
        : {condExp : int, kodairaCode : string, tamagawa : int} =
    let
      val k = #nf e
      val ctx = #ctx e
      val p = #p pr
      val fDeg = #f pr
      val mp = Nf.modPrInit (k, pr)
      val ff = FiniteField.init (p, fDeg)
      val fctx = FiniteField.finiteFieldCtx ff
      val rFf = #ring (#field fctx)
      val pi = Ideal.appr (k, Ideal.fromPrime (k, pr))
      val invPi = Nf.eltDiv (k, Nf.one k, pi)

      fun powElt (x, e0) =
        if e0 = 0 then Nf.one k
        else if e0 > 0 then Nf.eltPow (k, x, IntInf.fromInt e0)
        else Nf.eltPow (k, invPi, IntInf.fromInt (~e0))

      fun nfNeg x = Nf.eltSub (k, Nf.zero k, x)
      fun valPr x = case Nf.eltVal (k, x, pr) of NONE => 1000000 | SOME v => v

      fun divPiK (x : Nf.elt, m : int) : Nf.elt =
        if m = 0 then x
        else Nf.eltMul (k, x, powElt (pi, ~m))

      fun mulPiK (x : Nf.elt, m : int) : Nf.elt =
        if m = 0 then x
        else Nf.eltMul (k, x, powElt (pi, m))

      fun reduceModPr (x : Nf.elt) : FiniteField.elt = Nf.modPr (k, x, mp)
      fun liftModPr (z : FiniteField.elt) : Nf.elt = Nf.modPrLift (k, z, mp)
      val _ = (ff, fctx, liftModPr)

      (* Solve quadratic T^2 + c1 T + c0 = 0 mod pr by checking F_q elements or FiniteField operations *)
      (* Wait: we don't have direct access to mp's FiniteField.field handle from Nf.modPr,
         EXCEPT for fDeg = 1 where FiniteField.ofInt works, OR using Frobenius/Nf.eltPowModPr! *)
      fun quadRootsModPr (c2 : Nf.elt, c1 : Nf.elt, c0 : Nf.elt) : Nf.elt list =
        let
          val qNorm = powInf (p, fDeg)
        in
          if fDeg = 1 then
            let
              val ff1 = FiniteField.init (p, 1)
              fun ff0 elt =
                let val cs = FiniteField.toCoeffs (ff1, reduceModPr elt)
                in if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0) end
              val a = ff0 c2
              val b = ff0 c1
              val c = ff0 c0
              val rts =
                if p = twoI then
                  (if c = zeroI then [zeroI] else []) @
                  (if modPos (IntInf.+ (IntInf.+ (a, b), c), twoI) = zeroI then [oneI] else [])
                else if modPos (a, p) = zeroI then
                  if modPos (b, p) = zeroI then []
                  else [modPos (IntInf.* (IntInf.~ c, invModP ("Ell.localRedNf", b, p)), p)]
                else
                  let
                    val disc = modPos (IntInf.- (IntInf.* (b, b), IntInf.* (fourI, IntInf.* (a, c))), p)
                    val inv2a = invModP ("Ell.localRedNf", IntInf.* (twoI, a), p)
                  in
                    case sqrtModP (disc, p) of
                      NONE => []
                    | SOME s =>
                        let
                          val x1 = modPos (IntInf.* (IntInf.+ (IntInf.~ b, s), inv2a), p)
                          val x2 = modPos (IntInf.* (IntInf.- (IntInf.~ b, s), inv2a), p)
                        in
                          if x1 = x2 then [x1] else [x1, x2]
                        end
                  end
            in
              List.map (fn v => liftModPr (FiniteField.ofInt (ff1, v))) rts
            end
          else
            (* General F_q = O_K / pr via PolyCtx over an F_q fieldCtx built from Nf.elt mod pr *)
            let
              val prCtx : Nf.elt RingCtx.field_ctx = {
                ring = {
                  name = "O_K/pr",
                  isCommutative = true,
                  characteristic = p,
                  zero = Nf.zero k,
                  one = Nf.one k,
                  isZero = fn x => valPr x > 0,
                  equal = fn (a, b) => valPr (Nf.eltSub (k, a, b)) > 0,
                  compare = fn _ => EQUAL,
                  toString = fn _ => "<modpr>",
                  add = fn (a, b) => Nf.eltAdd (k, a, b),
                  sub = fn (a, b) => Nf.eltSub (k, a, b),
                  neg = nfNeg,
                  mul = fn (a, b) => Nf.eltMulModPr (k, a, b, mp),
                  fromInt = fn n => Nf.eltMul (k, Nf.one k, Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i => if i = 0 then Rational.fromIntInf n else Rational.zero))),
                  invOpt = fn a => if valPr a > 0 then NONE else SOME (Nf.eltDivModPr (k, Nf.one k, a, mp))
                },
                inv = fn a => Nf.eltDivModPr (k, Nf.one k, a, mp),
                divF = fn (a, b) => Nf.eltDivModPr (k, a, b, mp),
                fromRational = fn r =>
                  let
                    val num = Nf.eltMul (k, Nf.one k, Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i => if i = 0 then Rational.fromIntInf (Rational.num r) else Rational.zero)))
                    val den = Nf.eltMul (k, Nf.one k, Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i => if i = 0 then Rational.fromIntInf (Rational.den r) else Rational.zero)))
                  in
                    Nf.eltDivModPr (k, num, den, mp)
                  end
              }
              val _ = qNorm
              (* Use Cantor-Zassenhaus / gcd with x^q - x in prCtx[T]! *)
              val rPr = #ring prCtx
              val poly = PolyCtx.normalize rPr (Vector.fromList [c0, c1, c2])
              val xP = PolyCtx.normalize rPr (Vector.fromList [Nf.zero k, Nf.one k])
              val xqP = PolyCtx.powMod prCtx (xP, qNorm, poly)
              val g = PolyCtx.gcd prCtx (PolyCtx.sub rPr (xqP, xP), poly)
              val dg = PolyCtx.degree g
            in
              if dg <= 0 then []
              else if dg = 1 then [nfNeg (Vector.sub (g, 0))]
              else
                (* dg = 2: split in F_q[T]/(g) using full O_K/pr = F_{p^f} shifts *)
                let
                  val degK = Nf.degree k
                  val basisElts =
                    List.tabulate (degK, fn i =>
                      Nf.fromCoords (Vector.tabulate (degK, fn j =>
                        if j = i then Rational.one else Rational.zero)))
                in
                  if p = twoI then
                    let
                      fun trPoly (sElt : Nf.elt) =
                        let
                          val seed = PolyCtx.normalize rPr (Vector.fromList [Nf.zero k, sElt])
                          fun trSum (i, cur, acc) =
                            if i >= fDeg then acc
                            else
                              let val cur' = #2 (PolyCtx.divRem prCtx (PolyCtx.mul rPr (cur, cur), g))
                              in trSum (i + 1, cur', PolyCtx.add rPr (acc, cur)) end
                        in
                          trSum (0, seed, PolyCtx.normalize rPr (Vector.fromList []))
                        end
                      fun trySplit [] = []
                        | trySplit (s :: ss) =
                            let val f1 = PolyCtx.gcd prCtx (trPoly s, g) in
                              if PolyCtx.degree f1 = 1 then
                                let val r1 = nfNeg (Vector.sub (f1, 0))
                                    val r2 = Nf.eltSub (k, nfNeg (Vector.sub (g, 1)), r1)
                                in [r1, r2] end
                              else trySplit ss
                            end
                    in
                      trySplit (Nf.one k :: basisElts)
                    end
                  else
                    let
                      val halfQm1 = IntInf.quot (IntInf.- (qNorm, oneI), twoI)
                      val a1g = Vector.sub (g, 1)
                      val basisShifts =
                        Nf.zero k :: Nf.one k :: basisElts @
                        List.map (fn b => Nf.eltAdd (k, b, Nf.one k)) basisElts
                      fun tryShifts (step, rng, cands) =
                        let
                          val (shift, rng', cands') =
                            case cands of
                              s :: rest => (s, rng, rest)
                            | [] =>
                                let
                                  fun buildElt (i, acc, gRng) =
                                    if i >= degK then (acc, gRng)
                                    else
                                      let
                                        val (w0, gRng') = Random.word64 gRng
                                        val c = IntInf.rem (IntInf.fromInt (Word64.toInt (Word64.andb (w0, 0wx3FFFFFFF))), p)
                                        val term = Nf.eltMul (k, #fromInt rPr c, List.nth (basisElts, i))
                                      in
                                        buildElt (i + 1, Nf.eltAdd (k, acc, term), gRng')
                                      end
                                  val (s, rng1) = buildElt (0, Nf.zero k, rng)
                                in
                                  (s, rng1, [])
                                end
                          val lin = PolyCtx.normalize rPr (Vector.fromList [shift, Nf.one k])
                          val powP = PolyCtx.powMod prCtx (lin, halfQm1, g)
                          val f1 = PolyCtx.gcd prCtx (PolyCtx.sub rPr (powP, PolyCtx.normalize rPr (Vector.fromList [Nf.one k])), g)
                        in
                          if PolyCtx.degree f1 = 1 then
                            let
                              val r1 = nfNeg (Vector.sub (f1, 0))
                              val r2 = Nf.eltSub (k, nfNeg a1g, r1)
                            in
                              [r1, r2]
                            end
                          else if step > 60 then []
                          else tryShifts (step + 1, rng', cands')
                        end
                    in
                      tryShifts (0, Random.fromSeed 0w777, basisShifts)
                    end
                end
            end
        end

      fun hasDistinctQuadBar (c2 : Nf.elt, c1 : Nf.elt, c0 : Nf.elt) : bool =
        if p = twoI then valPr c1 = 0
        else
          let
            val disc = Nf.eltSub (k, Nf.eltMul (k, c1, c1),
                                     Nf.eltMul (k, Nf.eltMul (k, #fromInt (#ring ctx) fourI, c2), c0))
          in
            valPr disc = 0
          end

      (* Analyze monic cubic P(T) = T^3 + c2 T^2 + c1 T + c0 mod pr *)
      fun analyzeCubicModPr (c2 : Nf.elt, c1 : Nf.elt, c0 : Nf.elt)
            : int * Nf.elt option * Nf.elt option * int =
        let
          val qNorm = powInf (p, fDeg)
          val prCtx : Nf.elt RingCtx.field_ctx = {
            ring = {
              name = "O_K/pr",
              isCommutative = true,
              characteristic = p,
              zero = Nf.zero k,
              one = Nf.one k,
              isZero = fn x => valPr x > 0,
              equal = fn (a, b) => valPr (Nf.eltSub (k, a, b)) > 0,
              compare = fn _ => EQUAL,
              toString = fn _ => "<modpr>",
              add = fn (a, b) => Nf.eltAdd (k, a, b),
              sub = fn (a, b) => Nf.eltSub (k, a, b),
              neg = nfNeg,
              mul = fn (a, b) => Nf.eltMulModPr (k, a, b, mp),
              fromInt = fn n => Nf.eltMul (k, Nf.one k, Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i => if i = 0 then Rational.fromIntInf n else Rational.zero))),
              invOpt = fn a => if valPr a > 0 then NONE else SOME (Nf.eltDivModPr (k, Nf.one k, a, mp))
            },
            inv = fn a => Nf.eltDivModPr (k, Nf.one k, a, mp),
            divF = fn (a, b) => Nf.eltDivModPr (k, a, b, mp),
            fromRational = fn _ => Nf.zero k
          }
          val rPr = #ring prCtx
          val poly = PolyCtx.normalize rPr (Vector.fromList [c0, c1, c2, Nf.one k])
          val deriv = PolyCtx.deriv rPr poly
          val g = PolyCtx.gcd prCtx (poly, deriv)
          val dg = PolyCtx.degree g
          val xP = PolyCtx.normalize rPr (Vector.fromList [Nf.zero k, Nf.one k])
          val xqP = PolyCtx.powMod prCtx (xP, qNorm, poly)
          val split1 = PolyCtx.gcd prCtx (PolyCtx.sub rPr (xqP, xP), poly)
          val fpRoots = PolyCtx.degree split1
        in
          if dg = 0 then (3, NONE, NONE, fpRoots)
          else if p = twoI then
            (* In char 2, deriv = T^2 + c1 so dg = 2 for both double (r^2 = c1, simple = c2) and triple (r = c2) *)
            let
              val r = Nf.eltPowModPr (k, c1, powInf (twoI, fDeg - 1), mp)
            in
              if valPr (Nf.eltSub (k, r, c2)) > 0 then (1, NONE, SOME r, 1)
              else (2, SOME r, NONE, 2)
            end
          else if dg = 1 then
            let val rDbl = nfNeg (Vector.sub (g, 0))
            in (2, SOME rDbl, NONE, fpRoots) end
          else
            (* dg = 2 (char <> 2) or dg = 3 (char 3 with deriv = 0) *)
            if dg = 2 then
              let
                val twoInv = #inv prCtx (#fromInt rPr twoI)
                val rTrip = nfNeg (Nf.eltMulModPr (k, Vector.sub (g, 1), twoInv, mp))
              in
                (1, NONE, SOME rTrip, 1)
              end
            else
              let
                val exp3 = IntInf.quot (qNorm, threeI)
                val rTrip = Nf.eltPowModPr (k, nfNeg c0, exp3, mp)
              in
                (1, NONE, SOME rTrip, 1)
              end
        end

      (* Make pr-integral *)
      val pairs = [(#a1 (#model e), 1), (#a2 (#model e), 2), (#a3 (#model e), 3),
                   (#a4 (#model e), 4), (#a6 (#model e), 6)]
      val kDen =
        List.foldl (fn ((ai, deg), m) =>
          let val v = valPr ai in
            if v >= 0 then m else Int.max (m, (~v + deg - 1) div deg)
          end) 0 pairs
      val w0 =
        if kDen = 0 then #model e
        else changeCurveCtx ctx (#model e, {u = powElt (pi, ~kDen), r = Nf.zero k, s = Nf.zero k, t = Nf.zero k})

      val c2 = #fromInt (#ring ctx) twoI
      val c3 = #fromInt (#ring ctx) threeI
      val c4 = #fromInt (#ring ctx) fourI

      fun loop (w : Nf.elt weierstrass) : {condExp : int, kodairaCode : string, tamagawa : int} =
        let
          val inv = invariantsCtx ctx w
          val vDisc = valPr (#disc inv)
        in
          if vDisc = 0 then {condExp = 0, kodairaCode = "I0", tamagawa = 1}
          else
            let
              val {a1, a2, a3, a4, a6} = w
              (* Find singular point mod pr *)
              val (r0, t0) =
                if p = twoI then
                  let
                    val exp2 = IntInf.quot (powInf (p, fDeg), twoI)
                    val rx =
                      if valPr a1 = 0 then Nf.eltDivModPr (k, a3, a1, mp)
                      else Nf.eltPowModPr (k, a4, exp2, mp)
                    val rx2 = Nf.eltMulModPr (k, rx, rx, mp)
                    val rx3 = Nf.eltMulModPr (k, rx2, rx, mp)
                    val rhs = Nf.eltAdd (k, Nf.eltAdd (k, rx3, Nf.eltMulModPr (k, a2, rx2, mp)),
                                            Nf.eltAdd (k, Nf.eltMulModPr (k, a4, rx, mp), a6))
                    val ry = Nf.eltPowModPr (k, rhs, exp2, mp)
                  in
                    (rx, ry)
                  end
                else if p = threeI then
                  let
                    val exp3 = IntInf.quot (powInf (p, fDeg), threeI)
                    val rx =
                      if valPr (#b2 inv) = 0 then nfNeg (Nf.eltDivModPr (k, #b4 inv, #b2 inv, mp))
                      else Nf.eltPowModPr (k, nfNeg (#b6 inv), exp3, mp)
                    val ry = Nf.eltAdd (k, Nf.eltMulModPr (k, a1, rx, mp), a3)
                  in
                    (rx, ry)
                  end
                else
                  let
                    val twelve = #fromInt (#ring ctx) twelveI
                    val rx =
                      if valPr (#c4 inv) > 0 then
                        nfNeg (Nf.eltDivModPr (k, #b2 inv, twelve, mp))
                      else
                        let
                          val num = nfNeg (Nf.eltAdd (k, #c6 inv, Nf.eltMulModPr (k, #b2 inv, #c4 inv, mp)))
                          val den = Nf.eltMulModPr (k, twelve, #c4 inv, mp)
                        in
                          Nf.eltDivModPr (k, num, den, mp)
                        end
                    val ry = nfNeg (Nf.eltDivModPr (k, Nf.eltAdd (k, Nf.eltMulModPr (k, a1, rx, mp), a3), c2, mp))
                  in
                    (rx, ry)
                  end
              val w1 = changeCurveCtx ctx (w, {u = Nf.one k, r = r0, s = Nf.zero k, t = t0})
              val inv1 = invariantsCtx ctx w1
            in
              if valPr (#b2 inv1) = 0 then
                let
                  val nR = List.length (quadRootsModPr (Nf.one k, #a1 w1, nfNeg (#a2 w1)))
                  val tam = if nR = 2 then vDisc else if vDisc mod 2 = 0 then 2 else 1
                in
                  {condExp = 1, kodairaCode = "I" ^ Int.toString vDisc, tamagawa = tam}
                end
              else if valPr (#a6 w1) < 2 then
                {condExp = vDisc, kodairaCode = "II", tamagawa = 1}
              else
                let
                  val s0 =
                        if p = twoI then
                          let val exp2 = IntInf.quot (powInf (p, fDeg), twoI)
                          in Nf.eltPowModPr (k, #a2 w1, exp2, mp) end
                        else
                          nfNeg (Nf.eltDivModPr (k, #a1 w1, c2, mp))
                      val w2 = changeCurveCtx ctx (w1, {u = Nf.one k, r = Nf.zero k, s = s0, t = Nf.zero k})
                      val inv2 = invariantsCtx ctx w2
                    in
                      if valPr (#b8 inv2) < 3 then
                        {condExp = vDisc - 1, kodairaCode = "III", tamagawa = 2}
                      else if valPr (#b6 inv2) < 3 then
                        let
                          val a3_1 = divPiK (#a3 w2, 1)
                          val a6_2 = divPiK (#a6 w2, 2)
                          val nR = List.length (quadRootsModPr (Nf.one k, a3_1, nfNeg a6_2))
                        in
                          {condExp = vDisc - 2, kodairaCode = "IV", tamagawa = if nR = 2 then 3 else 1}
                        end
                      else
                        let
                          val t1 =
                            if p = twoI then
                              let val exp2 = IntInf.quot (powInf (p, fDeg), twoI)
                              in Nf.eltPowModPr (k, divPiK (#a6 w2, 2), exp2, mp) end
                            else
                              nfNeg (Nf.eltDivModPr (k, divPiK (#a3 w2, 1), c2, mp))
                          val w3 = changeCurveCtx ctx (w2, {u = Nf.one k, r = Nf.zero k, s = Nf.zero k, t = mulPiK (t1, 1)})
                          val c2m = divPiK (#a2 w3, 1)
                          val c1m = divPiK (#a4 w3, 2)
                          val c0m = divPiK (#a6 w3, 3)
                          val (nDist, dblOpt, tripOpt, fpRoots) = analyzeCubicModPr (c2m, c1m, c0m)
                        in
                          if nDist = 3 then
                            {condExp = vDisc - 4, kodairaCode = "I*0", tamagawa = 1 + fpRoots}
                          else
                            case dblOpt of
                              SOME r1 =>
                                let
                                  val w4 = changeCurveCtx ctx (w3, {u = Nf.one k, r = mulPiK (r1, 1), s = Nf.zero k, t = Nf.zero k})
                                  fun inLoop (n, wn) =
                                    if n mod 2 = 1 then
                                      let
                                        val m = (n + 3) div 2
                                        val a3k = divPiK (#a3 wn, m)
                                        val a6k = divPiK (#a6 wn, n + 3)
                                      in
                                        if hasDistinctQuadBar (Nf.one k, a3k, nfNeg a6k) then
                                          let val nR = List.length (quadRootsModPr (Nf.one k, a3k, nfNeg a6k))
                                          in {condExp = vDisc - 4 - n, kodairaCode = "I*" ^ Int.toString n,
                                              tamagawa = if nR = 2 then 4 else 2} end
                                        else
                                          let
                                            val y0 = case quadRootsModPr (Nf.one k, a3k, nfNeg a6k) of
                                                       z :: _ => z | [] => Nf.zero k
                                            val wn' = changeCurveCtx ctx (wn, {u = Nf.one k, r = Nf.zero k, s = Nf.zero k, t = mulPiK (y0, m)})
                                          in
                                            inLoop (n + 1, wn')
                                          end
                                      end
                                    else
                                      let
                                        val m = n div 2
                                        val a21 = divPiK (#a2 wn, 1)
                                        val a4k = divPiK (#a4 wn, m + 2)
                                        val a6k = divPiK (#a6 wn, 2 * m + 3)
                                      in
                                        if hasDistinctQuadBar (a21, a4k, a6k) then
                                          let val nR = List.length (quadRootsModPr (a21, a4k, a6k))
                                          in {condExp = vDisc - 4 - n, kodairaCode = "I*" ^ Int.toString n,
                                              tamagawa = if nR = 2 then 4 else 2} end
                                        else
                                          let
                                            val x0 = case quadRootsModPr (a21, a4k, a6k) of
                                                       z :: _ => z | [] => Nf.zero k
                                            val wn' = changeCurveCtx ctx (wn, {u = Nf.one k, r = mulPiK (x0, m + 1), s = Nf.zero k, t = Nf.zero k})
                                          in
                                            inLoop (n + 1, wn')
                                          end
                                      end
                                in
                                  inLoop (1, w4)
                                end
                            | NONE =>
                                let
                                  val r1 = case tripOpt of SOME z => z | NONE => Nf.zero k
                                  val w4 = changeCurveCtx ctx (w3, {u = Nf.one k, r = mulPiK (r1, 1), s = Nf.zero k, t = Nf.zero k})
                                  val a3_2 = divPiK (#a3 w4, 2)
                                  val a6_4 = divPiK (#a6 w4, 4)
                                in
                                  if hasDistinctQuadBar (Nf.one k, a3_2, nfNeg a6_4) then
                                    let val nR = List.length (quadRootsModPr (Nf.one k, a3_2, nfNeg a6_4))
                                    in {condExp = vDisc - 6, kodairaCode = "IV*",
                                        tamagawa = if nR = 2 then 3 else 1} end
                                  else
                                    let
                                      val y0 = case quadRootsModPr (Nf.one k, a3_2, nfNeg a6_4) of
                                                 z :: _ => z | [] => Nf.zero k
                                      val w5 = changeCurveCtx ctx (w4, {u = Nf.one k, r = Nf.zero k, s = Nf.zero k, t = mulPiK (y0, 2)})
                                    in
                                      if valPr (#a4 w5) < 4 then
                                        {condExp = vDisc - 7, kodairaCode = "III*", tamagawa = 2}
                                      else if valPr (#a6 w5) < 6 then
                                        {condExp = vDisc - 8, kodairaCode = "II*", tamagawa = 1}
                                      else
                                        loop (changeCurveCtx ctx (w5, {u = pi, r = Nf.zero k, s = Nf.zero k, t = Nf.zero k}))
                                    end
                                end
                        end
                    end
            end
        end
      val _ = (c3, c4)
    in
      loop w0
    end

  fun globalRedNf (b : Bnf.t, e : curve_nf) : {conductor : Ideal.t, tamagawaProd : IntInf.int} =
    let
      val k = Bnf.nf b
    in
      if Nf.pol k <> Nf.pol (#nf e) then
        MathError.raiseError (MathError.RingMismatch, "Ell.globalRedNf", "number field mismatch")
      else
        let
          val {a1, a2, a3, a4, a6} = #model e
          fun denomOf x =
            Vector.foldl (fn (r, l) => Rational.lcm (l, Rational.den r)) oneI (Nf.toCoords x)
          val dLcm =
            Rational.lcm (denomOf a1,
              Rational.lcm (denomOf a2,
                Rational.lcm (denomOf a3,
                  Rational.lcm (denomOf a4, denomOf a6))))
          val wInt =
            if dLcm = oneI then #model e
            else
              let
                val invD = Rational.make (oneI, dLcm)
                val uElt = Nf.fromCoords (Vector.tabulate (Nf.degree k, fn i => if i = 0 then invD else Rational.zero))
              in
                changeCurveCtx (#ctx e) (#model e, {u = uElt, r = Nf.zero k, s = Nf.zero k, t = Nf.zero k})
              end
          val discInt = #disc (invariantsCtx (#ctx e) wInt)
          val discIdl = Ideal.hnf (k, [discInt])
          val facs = Ideal.factor (k, discIdl)
        in
          List.foldl (fn ((pr, _), {conductor, tamagawaProd}) =>
            let
              val {condExp, tamagawa = tam, ...} = localRedNf (e, pr)
              val prPow =
                if condExp = 0 then Ideal.fromInt (k, oneI)
                else Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt condExp)
            in
              {conductor = Ideal.mul (k, conductor, prPow),
               tamagawaProd = IntInf.* (tamagawaProd, IntInf.fromInt tam)}
            end) {conductor = Ideal.fromInt (k, oneI), tamagawaProd = oneI} facs
        end
    end

  fun torsNf (e : curve_nf) : {group : AbelianGroup.t, gens : Nf.elt point list} =
    let
      val k = #nf e
      val ctx = #ctx e
      val w = #model e
      val degK = Nf.degree k

      fun ordinateNf (x : Nf.elt) : Nf.elt list =
        let
          val {a1, a2, a3, a4, a6} = w
          val b = Nf.eltAdd (k, Nf.eltMul (k, a1, x), a3)
          val x2 = Nf.eltMul (k, x, x)
          val x3 = Nf.eltMul (k, x2, x)
          val c = Nf.eltAdd (k, Nf.eltAdd (k, x3, Nf.eltMul (k, a2, x2)),
                                Nf.eltAdd (k, Nf.eltMul (k, a4, x), a6))
          val c4Elt = #fromInt (#ring ctx) fourI
          val disc = Nf.eltAdd (k, Nf.eltMul (k, b, b), Nf.eltMul (k, c4Elt, c))
        in
          if disc = Nf.zero k then
            let val twoElt = #fromInt (#ring ctx) twoI
            in [Nf.eltDiv (k, Nf.eltSub (k, Nf.zero k, b), twoElt)] end
          else
            case Nf.eltIsSquare (k, disc) of
              NONE => []
            | SOME s =>
                let
                  val twoElt = #fromInt (#ring ctx) twoI
                  val y1 = Nf.eltDiv (k, Nf.eltSub (k, s, b), twoElt)
                  val y2 = Nf.eltDiv (k, Nf.eltSub (k, Nf.zero k, Nf.eltAdd (k, b, s)), twoElt)
                in
                  [y1, y2]
                end
        end

      fun isGoodPr (pr : Nf.prime_ideal) : bool =
        let
          val p = #p pr
          fun ok x = case Nf.eltVal (k, x, pr) of NONE => true | SOME v => v >= 0
          val {a1, a2, a3, a4, a6} = w
        in
          IntInf.> (p, IntInf.fromInt (degK + 1))
          andalso ok a1 andalso ok a2 andalso ok a3 andalso ok a4 andalso ok a6
          andalso (Nf.eltVal (k, #disc e, pr) = SOME 0)
        end

      (* Collect good prime ideals of degree 1 (so O_K / pr ~= F_p) for tight torsion order bound *)
      fun collectBounds (p, count, gAcc) =
        if count >= 4 then gAcc
        else
          let
            val prs = Ideal.primeDec (k, p, NONE)
            val goodDeg1 = List.filter (fn pr => #f pr = 1 andalso isGoodPr pr) prs
            val (c', g') =
              List.foldl (fn (pr, (cnt, ga)) =>
                if cnt >= 4 then (cnt, ga)
                else
                  let
                    val mp = Nf.modPrInit (k, pr)
                    val ff = FiniteField.init (p, 1)
                    fun toFf x =
                      let val r = Nf.modPr (k, x, mp)
                      in FiniteField.fromCoeffs (ff, FiniteField.toCoeffs (ff, r)) end
                    val wFf = {
                      a1 = toFf (#a1 w), a2 = toFf (#a2 w), a3 = toFf (#a3 w),
                      a4 = toFf (#a4 w), a6 = toFf (#a6 w)
                    }
                    val card = cardFf (MathData.defaultConfig, initFf (ff, wFf))
                    val ga' = if ga = zeroI then card else FactorInt.gcd (ga, card)
                  in
                    (cnt + 1, ga')
                  end) (count, gAcc) goodDeg1
          in
            collectBounds (Prime.nextPrime (IntInf.+ (p, oneI)), c', g')
          end

      val bound = collectBounds (Prime.nextPrime (IntInf.fromInt (Int.max (3, degK + 2))), 0, zeroI)
    in
      if bound <= oneI then {group = AbelianGroup.fromCyc [], gens = []}
      else
        let
          val {factors = boundFacs, ...} = FactorInt.factorInt bound
          fun isDivNf (target : Nf.elt point, ell : int) : Nf.elt point list =
            case target of
              Inf =>
                if ell = 2 then
                  let
                    val poly = PolyCtx.normalize (#ring ctx) (Vector.fromList
                      [#b6 e, Nf.eltMul (k, #fromInt (#ring ctx) twoI, #b4 e),
                       #b2 e, #fromInt (#ring ctx) fourI])
                    val xs = Nf.rootsPoly (k, poly)
                  in
                    List.concat (List.map (fn x => List.map (fn y => Affine (x, y)) (ordinateNf x)) xs)
                  end
                else
                  let
                    val dPol = divPolCtx ctx (w, ell)
                    val xs = Nf.rootsPoly (k, dPol)
                  in
                    List.concat (List.map (fn x =>
                      List.mapPartial (fn y =>
                        let val q = Affine (x, y)
                        in if mulCtx ctx (w, q, IntInf.fromInt ell) = Inf then SOME q else NONE end)
                        (ordinateNf x)) xs)
                  end
            | Affine (x0, _) =>
                let
                  val (phiN, psi2N) = xnCtx ctx (w, ell)
                  val rCtx = #ring ctx
                  val eqPoly = PolyCtx.sub rCtx (phiN, PolyCtx.mul rCtx (PolyCtx.normalize rCtx (Vector.fromList [x0]), psi2N))
                  val xs = Nf.rootsPoly (k, eqPoly)
                in
                  List.concat (List.map (fn x =>
                    List.mapPartial (fn y =>
                      let val q = Affine (x, y)
                      in if mulCtx ctx (w, q, IntInf.fromInt ell) = target then SOME q else NONE end)
                      (ordinateNf x)) xs)
                end

          (* Enumerate ell-Sylow subgroup for each prime ell | bound *)
          fun sylowNf (prime : IntInf.int, maxExp : int)
                : IntInf.int * Nf.elt point * IntInf.int * Nf.elt point option =
            let
              val ell = IntInf.toInt prime
              val ptsEll = isDivNf (Inf, ell)
            in
              case ptsEll of
                [] => (oneI, Inf, oneI, NONE)
              | _ =>
                  (* Build full ell-Sylow subgroup of points in E(K)[ell^k] *)
                  let
                    fun addUnique (pt, acc) =
                      if List.exists (fn q => q = pt) acc then acc else pt :: acc
                    fun genSubgroup pts =
                      let
                        val initPts = List.foldl addUnique [] (Inf :: pts)
                        fun close (cur, []) = cur
                          | close (cur, p :: ps) =
                              let
                                val cur' = List.foldl (fn (q, a) => addUnique (addCtx ctx (w, p, q), a)) cur cur
                              in
                                close (cur', ps)
                              end
                        fun iter prev =
                          let val nxt = close (prev, prev)
                          in if List.length nxt = List.length prev then prev else iter nxt end
                      in
                        iter initPts
                      end
                    fun liftLayer (curPts, expNow) =
                      if expNow >= maxExp then curPts
                      else
                        let
                          val lifted = List.concat (List.map (fn pt =>
                            if pt = Inf then [] else isDivNf (pt, ell)) curPts)
                        in
                          if List.null lifted then curPts
                          else liftLayer (genSubgroup (curPts @ lifted), expNow + 1)
                        end
                    val allSylow = liftLayer (genSubgroup ptsEll, 1)
                    fun ptOrd pt =
                      let
                        fun go (k0, cur) =
                          if cur = Inf then k0
                          else go (IntInf.* (k0, prime), mulCtx ctx (w, cur, prime))
                      in
                        if pt = Inf then oneI else go (prime, mulCtx ctx (w, pt, prime))
                      end
                    val withOrds = List.map (fn pt => (pt, ptOrd pt)) allSylow
                    val (g1, o1) =
                      List.foldl (fn ((pt, ord), (bp, bo)) =>
                        if IntInf.> (ord, bo) then (pt, ord) else (bp, bo)) (Inf, oneI) withOrds
                    val totalOrd = IntInf.fromInt (List.length allSylow)
                    val o2 = IntInf.quot (totalOrd, o1)
                  in
                    if o2 = oneI then (o1, g1, oneI, NONE)
                    else
                      let
                        fun powersOf (pt, ord) =
                          let
                            val ordInt = IntInf.toInt ord
                            fun go (i, cur, acc) =
                              if i >= ordInt then acc
                              else go (i + 1, addCtx ctx (w, cur, pt), cur :: acc)
                          in
                            go (0, Inf, [])
                          end
                        val g1Sub = powersOf (g1, o1)
                        val g2Opt =
                          List.find (fn (pt, ord) =>
                            ord = o2 andalso
                            let val top = mulCtx ctx (w, pt, IntInf.quot (o2, prime))
                            in not (List.exists (fn q => q = top) g1Sub) end) withOrds
                        val g2 = case g2Opt of SOME (p2, _) => p2 | NONE => Inf
                      in
                        (o1, g1, o2, SOME g2)
                      end
                  end
            end

          val sylows = List.map (fn (pr, ex) => sylowNf (pr, ex)) boundFacs
          val d1 = List.foldl (fn ((o1, _, _, _), a) => IntInf.* (a, o1)) oneI sylows
          val d2 = List.foldl (fn ((_, _, o2, _), a) => IntInf.* (a, o2)) oneI sylows
          val g1 = List.foldl (fn ((_, p1, _, _), a) => addCtx ctx (w, a, p1)) Inf sylows
          val g2 = List.foldl (fn ((_, _, _, p2Opt), a) =>
            case p2Opt of NONE => a | SOME p2 => addCtx ctx (w, a, p2)) Inf sylows
        in
          if d1 <= oneI then {group = AbelianGroup.fromCyc [], gens = []}
          else if d2 <= oneI then {group = AbelianGroup.fromCyc [d1], gens = [g1]}
          else {group = AbelianGroup.fromCyc [d1, d2], gens = [g1, g2]}
        end
    end
end
