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

  type sea_hook = int -> IntInf.int vector vector option

  type ell_entry_raw = {
    name : string,
    model : Rational.t list,
    generators : (Rational.t * Rational.t) list
  }

  type ell_hook = int -> ell_entry_raw list option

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
  fun divPolTable (ctx : 'a RingCtx.field_ctx, w : 'a weierstrass, n : int)
        : (int -> 'a PolyCtx.poly) * 'a PolyCtx.poly =
    let
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, "Ell.divPolCtx", "n must be >= 0")
        else if n > 500 then
          MathError.raiseError (MathError.Budget, "Ell.divPolCtx", "division polynomial index exceeds budget (500)")
        else ()
      val r = #ring ctx
      val one = #one r
      val fromI = #fromInt r
      val add = #add r
      val sub = #sub r
      val mul = #mul r
      val psub = PolyCtx.sub r
      val pmul = PolyCtx.mul r
      val pnorm = PolyCtx.normalize r
      val zeroP = pnorm (Vector.fromList [])
      val oneP = pnorm (Vector.fromList [one])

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
                    (* Exact recurrence in all characteristics (since f_2 = 1 absorbs psi_2 = 2y + a1 x + a3):
                       f_{2m} = f_m * (f_{m+2} * f_{m-1}^2 - f_{m-2} * f_{m+1}^2) *)
                    let
                      val m = k div 2
                      val fm = getF m
                      val fm2 = getF (m + 2)
                      val fmm1 = getF (m - 1)
                      val fmm2 = getF (m - 2)
                      val fm1 = getF (m + 1)
                      val diff = psub (pmul (fm2, pmul (fmm1, fmm1)),
                                       pmul (fmm2, pmul (fm1, fm1)))
                    in
                      pmul (fm, diff)
                    end
              in
                Array.update (tbl, k, SOME res);
                res
              end
    in
      (getF, polyB)
    end

  fun divPolParts (ctx : 'a RingCtx.field_ctx, w : 'a weierstrass, n : int)
        : 'a PolyCtx.poly * 'a PolyCtx.poly =
    let
      val (getF, polyB) = divPolTable (ctx, w, n)
    in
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
        val (getF, polyB) = divPolTable (ctx, w, n + 1)
        val fnNext = getF (n + 1)
        val fnCur = getF n
        val fnPrev = getF (n - 1)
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

  (* Deterministic local-uniformizer leading-coefficient Miller evaluation of f_{m, P} at Q.
     Works in all characteristics and even when Q in <P> or ord(P) strictly divides m. *)
  fun millerLC (ctx : 'a RingCtx.field_ctx, w : 'a weierstrass,
                p : 'a point, q : 'a point, m : IntInf.int) : 'a =
    let
      val r = #ring ctx
      val zero = #zero r
      val one = #one r
      val add = #add r
      val sub = #sub r
      val neg = #neg r
      val mul = #mul r
      val isZero = #isZero r
      val equal = #equal r
      val fromI = #fromInt r
      val inv = #inv ctx
      val divF = #divF ctx
      val {a1, a2, a3, a4, ...} = w
    in
      case (p, q) of
        (Inf, _) => one
      | (_, Inf) => one
      | (Affine _, Affine (xq, yq)) =>
          let
            val two = fromI twoI
            val three = fromI threeI
            val fx = sub (mul (a1, yq),
                          add (mul (three, mul (xq, xq)),
                               add (mul (two, mul (a2, xq)), a4)))
            val fy = add (mul (two, yq), add (mul (a1, xq), a3))
            val c20 = neg (add (mul (three, xq), a2))
            val c11 = a1
            val c30 = neg one
            (* Local uniformizer expansion (dx(t), dy(t)) = (x1*t + x2*t^2 + x3*t^3, y1*t + y2*t^2 + y3*t^3) mod t^4 *)
            val (x1s, x2s, x3s, y1s, y2s, y3s) =
              if not (isZero fy) then
                let
                  val invFy = inv fy
                  val y1 = neg (mul (fx, invFy))
                  val y2 = neg (mul (add (c20, add (mul (c11, y1), mul (y1, y1))), invFy))
                  val y3 = neg (mul (add (mul (c11, y2), add (mul (two, mul (y1, y2)), c30)), invFy))
                in
                  (one, zero, zero, y1, y2, y3)
                end
              else if not (isZero fx) then
                let
                  val invFx = inv fx
                  val x2 = neg invFx
                  val x3 = neg (mul (mul (c11, x2), invFx))
                in
                  (zero, x2, x3, one, zero, zero)
                end
              else
                MathError.raiseError (MathError.Singular, "Ell.millerLC", "singular point on curve")

            fun lcLin (c0 : 'a, alpha : 'a, beta : 'a) : 'a =
              if not (isZero c0) then c0
              else
                let val c1 = add (mul (alpha, x1s), mul (beta, y1s)) in
                  if not (isZero c1) then c1
                  else
                    let val c2 = add (mul (alpha, x2s), mul (beta, y2s)) in
                      if not (isZero c2) then c2
                      else
                        let val c3 = add (mul (alpha, x3s), mul (beta, y3s)) in
                          if not (isZero c3) then c3
                          else MathError.raiseError (MathError.Singular, "Ell.millerLC",
                            "degenerate line intersection at point")
                        end
                    end
                end

            fun evalVert (a : 'a point) : 'a =
              case a of
                Inf => one
              | Affine (xa, _) => lcLin (sub (xq, xa), one, zero)

            fun evalLine (a : 'a point, b : 'a point) : 'a =
              case (a, b) of
                (Inf, _) => one
              | (_, Inf) => one
              | (Affine (x1, y1), Affine (x2, y2)) =>
                  if equal (x1, x2) then
                    let
                      val den = add (y1, add (y2, add (mul (a1, x1), a3)))
                    in
                      if isZero den then evalVert a
                      else
                        let
                          val num =
                            sub (add (mul (three, mul (x1, x1)),
                                      add (mul (two, mul (a2, x1)), a4)),
                                 mul (a1, y1))
                          val lam = divF (num, den)
                          val c0 = sub (sub (yq, y1), mul (lam, sub (xq, x1)))
                        in
                          lcLin (c0, neg lam, one)
                        end
                    end
                  else
                    let
                      val lam = divF (sub (y2, y1), sub (x2, x1))
                      val c0 = sub (sub (yq, y1), mul (lam, sub (xq, x1)))
                    in
                      lcLin (c0, neg lam, one)
                    end

            fun bitsOf (k : IntInf.int) : bool list =
              let
                fun go (n : IntInf.int, acc : bool list) : bool list =
                  if n = zeroI then acc
                  else
                    let val (q', rem) = IntInf.quotRem (n, twoI)
                    in go (q', (rem <> zeroI) :: acc) end
              in
                go (k, [])
              end
            val bs = bitsOf m
          in
            case bs of
              [] => one
            | _ :: rest =>
                let
                  fun step (bit : bool, (tPt : 'a point, fNum : 'a, fDen : 'a)) : 'a point * 'a * 'a =
                    let
                      val l1 = evalLine (tPt, tPt)
                      val t2 = addCtx ctx (w, tPt, tPt)
                      val v1 = evalVert t2
                      val fN1 = mul (mul (fNum, fNum), l1)
                      val fD1 = mul (mul (fDen, fDen), v1)
                    in
                      if bit then
                        case t2 of
                          Inf => (p, fN1, fD1)
                        | Affine _ =>
                            let
                              val l2 = evalLine (t2, p)
                              val t3 = addCtx ctx (w, t2, p)
                              val v2 = evalVert t3
                            in
                              (t3, mul (fN1, l2), mul (fD1, v2))
                            end
                      else (t2, fN1, fD1)
                    end
                  fun loop ([] : bool list, (_ : 'a point, fNum : 'a, fDen : 'a)) : 'a = divF (fNum, fDen)
                    | loop (b :: bs', state : 'a point * 'a * 'a) : 'a = loop (bs', step (b, state))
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
          let val r = #ring ctx in
            if m = oneI then #one r
            else
              case (p, q) of
                (Inf, _) => #one r
              | (_, Inf) => #one r
              | (Affine (xp, yp), Affine (xq, yq)) =>
                  if #equal r (xp, xq) andalso #equal r (yp, yq) then #one r
                  else
                    let
                      val fpq = millerLC (ctx, w, p, q, m)
                      val fqp = millerLC (ctx, w, q, p, m)
                      val ratio = #divF ctx (fpq, fqp)
                    in
                      if IntInf.rem (m, twoI) = oneI then #neg r ratio
                      else ratio
                    end
          end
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
      val s1 =
        if modPos (oddProd, fourI) = oneI then oddProd
        else IntInf.~ oddProd
      val s3 = IntInf.~ s1
      val candDiscs =
        sortUniqueInf [
          oneI,
          s1,
          IntInf.* (fourI, s3),
          IntInf.* (eightI, oddProd),
          IntInf.* (IntInf.fromInt (~8), oddProd)
        ]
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
              if kod = "IV*" orelse kod = "II*" then ArithFn.kronecker (c6p, threeI)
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
                else if kd >= 12 andalso (kod = "II*" orelse String.isPrefix "I*" kod) then ~1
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
                    if c6p = zeroI orelse k6 >= 12 then ~(bit (c4p, 2) * bit (c4p, 3))
                    else if k6 = 11 then bit (c4p, 2) * bit (c4p, 3)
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
                else if String.isPrefix "I*" kod then ~e6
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
                    if c4m4 = oneI then ~(bit (c4p, 2) * bit (c6p, 2))
                    else ~(bit (c4p, 2) * h6)
                  else (* I*2 / I*3 / I*4 / I*5 / I*6 *)
                    if c6m4 = oneI then ~(bit (c4p, 3))
                    else ~(bit (c4p, 2) * bit (c4p, 3))
                end
              else (* fp = 8 *)
                if kod = "III" then
                  if k6 = 8 then e6 * hd else e4 * h4
                else if k6 = 11 then e6 * h4
                else ~(e4 * h4) (* III* *)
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

  fun modularEqn (seaHookOpt : sea_hook option, level : int) : IntPoly.t vector =
    SpecialPoly.modularPoly {
      level = level,
      inv = SpecialPoly.InvJ,
      seadataHook = seaHookOpt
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
              val () =
                if IntInf.> (m, IntInf.fromInt 2000000) then
                  MathError.raiseError (MathError.Budget, "Ell.cardFf", "BSGS table size exceeds budget")
                else ()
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
          val deg = FiniteField.degree f
        in
          if p = twoI then NONE
          else
            let
              val pBound = if IntInf.> (p, IntInf.fromInt 1000000000) then 1000000000 else IntInf.toInt p
              fun isNonSq x =
                not (FiniteField.isZero x) andalso not (Option.isSome (FiniteField.sqrtOpt (f, x)))
              fun drawElt (rng : Random.gen) : FiniteField.elt * Random.gen =
                let
                  fun drawC (i, acc, g) =
                    if i >= deg then (FiniteField.fromCoeffs (f, Vector.fromList (List.rev acc)), g)
                    else
                      let val (v, g') = Random.int (0, pBound - 1) g
                      in drawC (i + 1, IntInf.fromInt v :: acc, g') end
                in
                  drawC (0, [], rng)
                end
              fun findNonSq (tries : int, rng : Random.gen) : FiniteField.elt option =
                if tries >= 200 then NONE
                else
                  let
                    val (d, rng') =
                      if tries = 0 then (FiniteField.gen f, rng)
                      else if tries <= 10 then (FiniteField.ofInt (f, IntInf.fromInt (tries + 1)), rng)
                      else drawElt rng
                  in
                    if isNonSq d then SOME d
                    else findNonSq (tries + 1, rng')
                  end
            in
              case findNonSq (0, Random.fromSeed 0w13579) of
                NONE => NONE
              | SOME d =>
                  let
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

  (* Schoof step for prime ell >= 2 over general Weierstrass E / F_q (works in all chars >= 2) *)
  fun schoofTraceModEll (e : curve_ff, ell : int) : IntInf.int option =
    let
      val f = #ff e
      val ctx = #ctx e
      val r = #ring ctx
      val q = FiniteField.order f
      val p = FiniteField.prime f
      val w = #model e
      val ellInf = IntInf.fromInt ell
    in
      if ell = 2 then
        if p = twoI then
          SOME (if FiniteField.isZero (#a1 w) then zeroI else oneI)
        else
          let
            val (_, polyB) = divPolParts (ctx, w, 2)
            val degB = PolyCtx.degree polyB
          in
            if degB <= 0 then SOME (modPos (q, twoI))
            else
              let
                val leadB = Vector.sub (polyB, degB)
                val polyBMon = PolyCtx.normalize r (Vector.map (fn c => #divF ctx (c, leadB)) polyB)
                val xPoly = PolyCtx.normalize r (Vector.fromList [#zero r, #one r])
                val xqB = PolyCtx.powMod ctx (xPoly, q, polyBMon)
                val g2 = PolyCtx.gcd ctx (PolyCtx.sub r (xqB, xPoly), polyBMon)
              in
                if PolyCtx.degree g2 >= 1 then SOME (modPos (IntInf.+ (q, oneI), twoI))
                else SOME (modPos (q, twoI))
              end
          end
      else
      let
      val (fnPoly, polyB) = divPolParts (ctx, w, ell)
      val degF = PolyCtx.degree fnPoly
      fun makeMonic poly =
        let val d = PolyCtx.degree poly in
          if d <= 0 then poly
          else
            let val lc = Vector.sub (poly, d)
            in PolyCtx.normalize r (Vector.map (fn c => #divF ctx (c, lc)) poly) end
        end
      fun runWithMod (modPoly : FiniteField.elt PolyCtx.poly) : IntInf.int option =
        let
          val degMod = PolyCtx.degree modPoly
          val splitRef = ref (NONE : FiniteField.elt PolyCtx.poly option)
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

          (* Invert (u + v y) in R, recording a proper factor of modPoly if gcd is non-trivial *)
          fun rInv (u, v) =
            if PolyCtx.degree v < 0 then
              if PolyCtx.degree u < 0 then NONE
              else
                let val {g, u = invU, ...} = PolyCtx.gcdExt ctx (u, modPoly)
                    val dg = PolyCtx.degree g
                in
                  if dg = 0 then SOME (invU, zeroP)
                  else (if dg >= 1 andalso dg < degMod then splitRef := SOME (makeMonic g) else (); NONE)
                end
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
                      val dg = PolyCtx.degree g
                  in
                    if dg = 0 then SOME (pMul (conjU, invN), pMul (conjV, invN))
                    else (if dg >= 1 andalso dg < degMod then splitRef := SOME (makeMonic g) else (); NONE)
                  end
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
          fun substPoly (poly : FiniteField.elt PolyCtx.poly, v : FiniteField.elt PolyCtx.poly) =
            let
              val d = PolyCtx.degree poly
              fun go (i, acc) =
                if i < 0 then acc
                else go (i - 1, pAdd (pMul (acc, v), pConst (Vector.sub (poly, i))))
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
          val res =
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
        in
          case res of
            SOME tVal => SOME tVal
          | NONE =>
              (case !splitRef of
                 SOME g => runWithMod g
               | NONE => NONE)
        end
    in
      if degF <= 0 then NONE
      else runWithMod (makeMonic fnPoly)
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
                case invOrSplit (pMul (p2, s1)) of
                  NONE => NONE
                | SOME inv2s1 =>
                    case invOrSplit fCurve of
                      NONE => NONE
                    | SOME invFC =>
                        let
                          val num = pAdd (pMul (p3, pMul (x1, x1)), pA)
                          val lamOverY = pMul (num, pMul (inv2s1, invFC))
                          val lam2 = pMul (pMul (num, inv2s1), lamOverY)
                          val x3 = pSub (lam2, pAdd (x1, x2))
                          val s3 = pSub (pMul (lamOverY, pSub (x1, x3)), s1)
                        in
                          SOME (EAff (x3, s3))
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

  fun seaCardFf (seaHookOpt : sea_hook option, e : curve_ff) : IntInf.int =
    let
      val f = #ff e
      val p = FiniteField.prime f
      val q = FiniteField.order f
      val (sqrtQ, _) = MathBits.sqrtInt q
      val fourSqrtQ = IntInf.* (fourI, sqrtQ)
      val maxModularEll = 89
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
                    val phiOpt =
                      if ell <= 17 then SOME (modularEqn (seaHookOpt, ell))
                      else
                        case seaHookOpt of
                          NONE => NONE
                        | SOME hook =>
                            (case hook ell of
                               SOME rows =>
                                 if Vector.length rows = ell + 2 then
                                   SOME (Vector.map IntPoly.fromCoeffs rows)
                                 else NONE
                             | NONE => NONE)
                  in
                    case phiOpt of
                      NONE => bsgsCardFf (e, SOME (tMod, mMod), atkins)
                    | SOME phi =>
                        let
                          val ellInf = IntInf.fromInt ell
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
                            (* Atkin prime: verify Phi_ell(X, jE) is squarefree with uniform splitting degree dividing ell+1 *)
                            let
                              val isSqf = PolyCtx.degree (PolyCtx.gcd ctx (phiMonic, PolyCtx.deriv r phiMonic)) = 0
                            in
                              if not isSqf then seaLoop (nxt, tMod, mMod, atkins)
                              else
                                let
                                  val ddf = PolyCtx.factorDdf fctx phiMonic
                                  val degs = List.map #2 ddf
                                  val uniformOk =
                                    case degs of
                                      [] => false
                                    | r0 :: _ =>
                                        r0 >= 2 andalso (ell + 1) mod r0 = 0
                                        andalso List.all (fn d => d = r0) degs
                                in
                                  if not uniformOk then seaLoop (nxt, tMod, mMod, atkins)
                                  else
                                    let val allowed = atkinAllowedTraces (ell, q, degs) in
                                      if List.null allowed then seaLoop (nxt, tMod, mMod, atkins)
                                      else seaLoop (nxt, tMod, mMod, (ellInf, allowed) :: atkins)
                                    end
                                end
                            end
                        end
                  end
            in
              seaLoop (3, t2, twoI, [])
            end
    end

  fun cardFf (seaHookOpt : sea_hook option, e : curve_ff) : IntInf.int =
    let
      val q = FiniteField.order (#ff e)
    in
      if IntInf.<= (q, IntInf.fromInt 250) then cardDirectFf e
      else if IntInf.<= (q, IntInf.fromInt 100000000) then bsgsCardFf (e, NONE, [])
      else seaCardFf (seaHookOpt, e)
    end

  fun traceFf (seaHookOpt : sea_hook option, e : curve_ff) : IntInf.int =
    let
      val q = FiniteField.order (#ff e)
      val card = cardFf (seaHookOpt, e)
    in
      IntInf.- (IntInf.+ (q, oneI), card)
    end

  fun charPolyFf (seaHookOpt : sea_hook option, e : curve_ff) : IntPoly.t =
    let
      val q = FiniteField.order (#ff e)
      val aq = traceFf (seaHookOpt, e)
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

  fun logFf (seaHookOpt : sea_hook option, e : curve_ff, p : FiniteField.elt point,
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
            | NONE => cardFf (seaHookOpt, e)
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
                    val () =
                      if IntInf.> (m, IntInf.fromInt 2000000) then
                        MathError.raiseError (MathError.Budget, "Ell.logFf", "discrete log BSGS exceeds budget")
                      else ()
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

  fun groupFf (seaHookOpt : sea_hook option, e : curve_ff)
        : {group : AbelianGroup.t, gens : FiniteField.elt point list} =
    let
      val f = #ff e
      val ctx = #ctx e
      val w = #model e
      val card = cardFf (seaHookOpt, e)
    in
      if card = oneI then
        {group = AbelianGroup.fromInvariants (0, []), gens = []}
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
                          case logFf (seaHookOpt, e, qPt, g1, SOME o1) of
                            SOME _ => loop (g1, o1, g2Opt, o2, tries + 1, rng')
                          | NONE =>
                              (* Extract component orthogonal to <g1> *)
                              let
                                fun projectOut (pt, curOrd) =
                                  let
                                    val pStep = IntInf.quot (curOrd, prime)
                                    val ptTop = mulCtx ctx (w, pt, pStep)
                                  in
                                    case logFf (seaHookOpt, e, ptTop, g1, SOME o1) of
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
            {group = AbelianGroup.fromInvariants (0, [n1]), gens = [gen1]}
          else
            {group = AbelianGroup.fromInvariants (0, [n2, n1]), gens = [gen2, gen1]}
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
          val raw = millerLC (ctx, w, p, q, m)
        in
          FiniteField.pow (f, raw, expRed)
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
          else IntInf.rem (traceFf (NONE, e), p) = zeroI
        end
      else
        IntInf.rem (traceFf (NONE, e), p) = zeroI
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
            traceFf (NONE, eFf)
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
    else
      let
        val nInf = IntInf.fromInt n
        val (ptWork, absN) =
          if IntInf.< (nInf, zeroI) then (negCtx ratCtx (#model e, pt), IntInf.~ nInf)
          else (pt, nInf)
      in
        if absN = oneI then SOME ptWork
        else
          let
            val w = #model e
            val {factors, ...} = FactorInt.factorInt absN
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
                      val pts =
                        List.concat (List.map (fn x =>
                          List.map (fn y => Affine (x, y)) (ordinateQ (e, x))) xs)
                    in
                      Inf :: pts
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
            solveRec (ptWork, List.rev primeList)
          end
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
            val c = cardFf (NONE, initFf (ff, wFf))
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
                case isDivisible (eMin, pt, 4) of
                  SOME p8 => (8, p8)
                | NONE =>
                    (case isDivisible (eMin, pt, 2) of
                       SOME p4 => (4, p4)
                     | NONE => (2, pt))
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
          {group = AbelianGroup.fromInvariants (0, [twoI, IntInf.fromInt d1]),
           gens = [mapBack g2, mapBack cyc1Gen]}
      | NONE =>
          if d1 <= 1 then {group = AbelianGroup.fromInvariants (0, []), gens = []}
          else {group = AbelianGroup.fromInvariants (0, [IntInf.fromInt d1]), gens = [mapBack cyc1Gen]}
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
        val r6 = Rational.fromInt 6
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
            let
              val {factors = dFacs, ...} = FactorInt.factorInt (IntInf.abs d)
              val oddCmPrimes = List.mapPartial (fn (pr, _) =>
                if IntInf.> (pr, threeI) then SOME (IntInf.toInt pr) else NONE) dFacs
            in
              sortUniqueInts (2 :: 3 :: oddCmPrimes)
            end

      fun matchesIsogClass (cand : curve_q) : bool =
        #conductor (globalRed cand) = cond andalso
        List.all (fn (p, apVal) => ap (cand, p) = apVal) goodPrimes

      fun findMatchingTwist (cur : curve_q, j' : Rational.t) : curve_q option =
        let
          val eBase = initQ {model = fromJCtx ratCtx j', prec = #prec cur}
          val tBase = minimalTwist eBase
          val eMinT = #1 (minimalModel (twist (eBase, tBase)))
          val grMinT = globalRed eMinT
          val grCur = globalRed cur
          fun fpOf (gr : global_red, p : IntInf.int) : int =
            case List.find (fn (q, _) => q = p) (#localReds gr) of
              SOME (_, lr) => #condExp lr
            | NONE => 0
          val allOddPrimes =
            sortUniqueInf (List.filter (fn p => IntInf.>= (p, threeI))
              (List.map #1 (#localReds grMinT) @ List.map #1 (#localReds grCur)))
          val (forcedOdd, optOddRev) =
            List.foldl (fn (p, (fAcc, oAcc)) =>
              let
                val add0 = fpOf (grMinT, p) >= 2
                val add1 = fpOf (grCur, p) >= 2
              in
                if add0 andalso add1 then (fAcc, p :: oAcc)
                else if add0 orelse add1 then (IntInf.* (fAcc, p), oAcc)
                else (fAcc, oAcc)
              end) (oneI, []) allOddPrimes
          val optOdd =
            let val xs = List.rev optOddRev
            in if List.length xs <= 8 then xs else List.take (xs, 8) end
          fun subsets [] = [forcedOdd]
            | subsets (p :: rest) =
                let val sub = subsets rest
                in sub @ List.map (fn s => IntInf.* (p, s)) sub end
          val oddParts = subsets optOdd
          val candDiscs =
            sortUniqueInf (List.concat (List.map (fn oPart =>
              let
                val s1 = if modPos (oPart, fourI) = oneI then oPart else IntInf.~ oPart
                val s3 = IntInf.~ s1
              in
                (if oPart = oneI then [oneI] else []) @
                [s1, IntInf.* (fourI, s3), IntInf.* (eightI, oPart), IntInf.* (IntInf.fromInt (~8), oPart)]
              end) oddParts))
          val condMinT = #conductor grMinT
          val apMinTGood =
            List.mapPartial (fn (p, apCur) =>
              if IntInf.rem (condMinT, p) = zeroI then NONE
              else
                let val ap0 = ap (eMinT, p) in
                  if ap0 = zeroI then NONE else SOME (p, ap0, apCur)
                end) goodPrimes
          fun passesApFilter (d : IntInf.int) : bool =
            List.all (fn (p, ap0, apCur) =>
              IntInf.* (IntInf.fromInt (ArithFn.kronecker (d, p)), ap0) = apCur) apMinTGood
          fun tryList [] = NONE
            | tryList (d :: ds) =
                if not (passesApFilter d) then tryList ds
                else
                  let
                    val cand =
                      if d = oneI then eMinT
                      else #1 (minimalModel (twist (eMinT, d)))
                  in
                    if matchesIsogClass cand then SOME cand else tryList ds
                  end
        in
          tryList candDiscs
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
                if matchesIsogClass tgt then SOME tgt else NONE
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
                val phi = modularEqn (NONE, ell)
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
              in
                List.mapPartial (fn j' => findMatchingTwist (cur, j')) jRoots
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
                List.mapPartial (fn j' => findMatchingTwist (cur, j')) targets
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
                    val card = cardFf (NONE, initFf (ff, wFf))
                    val ga' = if ga = zeroI then card else FactorInt.gcd (ga, card)
                  in
                    (cnt + 1, ga')
                  end) (count, gAcc) goodDeg1
          in
            collectBounds (Prime.nextPrime (IntInf.+ (p, oneI)), c', g')
          end

      val bound = collectBounds (Prime.nextPrime (IntInf.fromInt (Int.max (3, degK + 2))), 0, zeroI)
    in
      if bound <= oneI then {group = AbelianGroup.fromInvariants (0, []), gens = []}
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
          if d1 <= oneI then {group = AbelianGroup.fromInvariants (0, []), gens = []}
          else if d2 <= oneI then {group = AbelianGroup.fromInvariants (0, [d1]), gens = [g1]}
          else {group = AbelianGroup.fromInvariants (0, [d2, d1]), gens = [g2, g1]}
        end
    end

  (* ---- Section 6: Formal Group & Taniyama ---- *)

  type curve_c = {
    model : ComplexBall.t weierstrass,
    b2 : ComplexBall.t,
    b4 : ComplexBall.t,
    b6 : ComplexBall.t,
    b8 : ComplexBall.t,
    c4 : ComplexBall.t,
    c6 : ComplexBall.t,
    disc : ComplexBall.t,
    jInv : ComplexBall.t,
    prec : int
  }

  type curve_padic = {
    field : Padic.field,
    model : Padic.t weierstrass,
    prec : int,
    b2 : Padic.t,
    b4 : Padic.t,
    b6 : Padic.t,
    b8 : Padic.t,
    c4 : Padic.t,
    c6 : Padic.t,
    disc : Padic.t
  }

  type rank_result = {
    lower : int,
    upper : int,
    sha2Rank : int,
    generators : Rational.t point list,
    proven : bool
  }

  type rank_ctx = {
    curve : curve_q,
    minCurve : curve_q,
    minChange : Rational.t change,
    conductor : IntInf.int,
    torsion : Rational.t point list,
    selmer2Upper : int,
    twoIsoPts : Rational.t point list
  }

  local
    fun formalWCoeffs (w : Rational.t weierstrass, relPrec : int) : Rational.t list =
      if relPrec <= 0 then []
      else if relPrec > 2000 then
        MathError.raiseError (MathError.Budget, "Ell.formalW", "precision exceeds formal group budget (2000)")
      else
        let
          val maxM = relPrec + 2
          val arr = Array.array (maxM + 1, Rational.zero)
          val w2Arr = Array.array (maxM + 1, Rational.zero)
          val () = if maxM >= 3 then Array.update (arr, 3, Rational.one) else ()
          val a1 = #a1 w and a2 = #a2 w and a3 = #a3 w and a4 = #a4 w and a6 = #a6 w
          fun sqAt k =
            let
              val hi = k - 3
              fun loop (i, acc) =
                if i > hi then acc
                else
                  let
                    val wi = Array.sub (arr, i)
                    val wj = Array.sub (arr, k - i)
                  in
                    loop (i + 1, Rational.+ (acc, Rational.* (wi, wj)))
                  end
            in
              if k < 6 then Rational.zero else loop (3, Rational.zero)
            end
          fun cubeAt k =
            let
              val hi = k - 6
              fun loop (i, acc) =
                if i > hi then acc
                else
                  let
                    val wi = Array.sub (arr, i)
                    val w2j = Array.sub (w2Arr, k - i)
                  in
                    loop (i + 1, Rational.+ (acc, Rational.* (wi, w2j)))
                  end
            in
              if k < 9 then Rational.zero else loop (3, Rational.zero)
            end
          fun fill m =
            if m > maxM then ()
            else
              let
                val sM = sqAt m
                val () = Array.update (w2Arr, m, sM)
                val t1 = Rational.* (a1, Array.sub (arr, m - 1))
                val t2 = Rational.* (a2, Array.sub (arr, m - 2))
                val t3 = Rational.* (a3, sM)
                val t4 = Rational.* (a4, Array.sub (w2Arr, m - 1))
                val t5 = Rational.* (a6, cubeAt m)
                val wm = Rational.+ (t1, Rational.+ (t2, Rational.+ (t3, Rational.+ (t4, t5))))
              in
                Array.update (arr, m, wm);
                fill (m + 1)
              end
          val () = fill 4
        in
          List.tabulate (relPrec, fn i => Array.sub (arr, i + 3))
        end

    val ratField = ratCtx
    val ratRing = #ring ratCtx
    fun mkSer (v : int, cs : Rational.t list) : Rational.t PowerSeries.ser =
      PowerSeries.fromCoeffs ratRing {valuation = v, coeffs = Vector.fromList cs}
    fun getCoeff (s : Rational.t PowerSeries.ser, k : int) : Rational.t =
      PowerSeries.coeff ratRing (s, k)
  in
    fun formalW (e : curve_q, n : int) : Rational.t PowerSeries.ser =
      if n < 0 then MathError.raiseError (MathError.Domain, "Ell.formalW", "precision must be non-negative")
      else if n = 0 then mkSer (3, [])
      else mkSer (3, formalWCoeffs (#model e, n))

    fun formalPoint (e : curve_q, n : int) : Rational.t PowerSeries.ser * Rational.t PowerSeries.ser =
      if n < 0 then MathError.raiseError (MathError.Domain, "Ell.formalPoint", "precision must be non-negative")
      else if n = 0 then
        (mkSer (~2, []), mkSer (~3, []))
      else
        let
          val wSer = formalW (e, n)
          val tSer = mkSer (1,
            List.tabulate (n, fn i => if i = 0 then Rational.one else Rational.zero))
          val negOneSer = mkSer (0,
            List.tabulate (n, fn i => if i = 0 then Rational.~ Rational.one else Rational.zero))
        in
          (PowerSeries.divF ratField (tSer, wSer), PowerSeries.divF ratField (negOneSer, wSer))
        end

    fun formalDiff (e : curve_q, n : int) : Rational.t PowerSeries.ser =
      if n < 0 then MathError.raiseError (MathError.Domain, "Ell.formalDiff", "precision must be non-negative")
      else if n = 0 then mkSer (0, [])
      else
        let
          val m = n + 3
          val w = #model e
          val (xSer, ySer) = formalPoint (e, m)
          val dx = PowerSeries.deriv ratRing xSer
          val a1x = PowerSeries.mul ratRing
            (mkSer (0, List.tabulate (m, fn i => if i = 0 then #a1 w else Rational.zero)), xSer)
          val a3s = mkSer (0,
            List.tabulate (m, fn i => if i = 0 then #a3 w else Rational.zero))
          val twoY = PowerSeries.mul ratRing
            (mkSer (0, List.tabulate (m, fn i => if i = 0 then Rational.fromInt 2 else Rational.zero)), ySer)
          val denom = PowerSeries.add ratRing (twoY, PowerSeries.add ratRing (a1x, a3s))
          val qSer = PowerSeries.divF ratField (dx, denom)
          val coeffs = List.tabulate (n, fn i => getCoeff (qSer, i))
        in
          mkSer (0, coeffs)
        end

    fun formalLog (e : curve_q, n : int) : Rational.t PowerSeries.ser =
      if n < 0 then MathError.raiseError (MathError.Domain, "Ell.formalLog", "precision must be non-negative")
      else if n = 0 then mkSer (1, [])
      else PowerSeries.intFormal ratField (formalDiff (e, n))

    fun formalExp (e : curve_q, n : int) : Rational.t PowerSeries.ser =
      if n < 0 then MathError.raiseError (MathError.Domain, "Ell.formalExp", "precision must be non-negative")
      else if n = 0 then mkSer (1, [])
      else PowerSeries.reverse ratField (formalLog (e, n))

    fun taniyama (e : curve_q, n : int) : Rational.t PowerSeries.ser * Rational.t PowerSeries.ser =
      if n < 1 then MathError.raiseError (MathError.Domain, "Ell.taniyama", "precision must be >= 1")
      else
        let
          val (eMin, _) = minimalModel e
          val m = n + 3
          val anVec = an (eMin, m)
          val zCoeffs = List.tabulate (m, fn i =>
            Rational./ (Rational.fromIntInf (Vector.sub (anVec, i)), Rational.fromInt (i + 1)))
          val zSer = mkSer (1, zCoeffs)
          val expZ = PowerSeries.compose ratField (formalExp (e, m), zSer)
          val wZ = PowerSeries.compose ratField (formalW (e, m), expZ)
          val negOneSer = mkSer (0,
            List.tabulate (m, fn i => if i = 0 then Rational.~ Rational.one else Rational.zero))
          val xE = PowerSeries.divF ratField (expZ, wZ)
          val yE = PowerSeries.divF ratField (negOneSer, wZ)
          val relP = n + 1
          val xTrim = mkSer (~2,
            List.tabulate (relP, fn i => getCoeff (xE, i - 2)))
          val yTrim = mkSer (~3,
            List.tabulate (relP, fn i => getCoeff (yE, i - 3)))
        in
          (xTrim, yTrim)
        end
  end

  (* ---- Section 7: Complex Analytic Curves ---- *)

  local
    fun cFieldCtx (prec : int) : ComplexBall.t RingCtx.field_ctx =
      let
        val wp = Int.max (prec + 32, 96)
        val rCtx : ComplexBall.t RingCtx.ring_ctx = {
          name = "C",
          isCommutative = true,
          characteristic = zeroI,
          zero = ComplexBall.zero,
          one = ComplexBall.one,
          isZero = ComplexBall.containsZero,
          equal = fn (a, b) => ComplexBall.containsZero (ComplexBall.sub wp (a, b)),
          compare = fn (a, b) =>
            let val d = ComplexBall.sub wp (a, b)
            in if ComplexBall.containsZero d then EQUAL
               else if BigFloat.lt (RealBall.mid (ComplexBall.re d), BigFloat.zero) then LESS else GREATER end,
          toString = fn z => ComplexBall.toString {digits = 16, mode = RealBall.FmtMidpoint} z,
          add = fn (a, b) => ComplexBall.add wp (a, b),
          sub = fn (a, b) => ComplexBall.sub wp (a, b),
          neg = ComplexBall.neg,
          mul = fn (a, b) => ComplexBall.mul wp (a, b),
          fromInt = ComplexBall.fromIntInf,
          invOpt = fn a => if ComplexBall.containsZero a then NONE else SOME (ComplexBall.inv wp a)
        }
      in
        {
          ring = rCtx,
          inv = fn a => ComplexBall.inv wp a,
          divF = fn (a, b) => ComplexBall.divide wp (a, b),
          fromRational = fn q => ComplexBall.fromRational wp q
        }
      end

    fun modelQToC (prec : int, w : Rational.t weierstrass) : ComplexBall.t weierstrass =
      {
        a1 = ComplexBall.fromRational prec (#a1 w),
        a2 = ComplexBall.fromRational prec (#a2 w),
        a3 = ComplexBall.fromRational prec (#a3 w),
        a4 = ComplexBall.fromRational prec (#a4 w),
        a6 = ComplexBall.fromRational prec (#a6 w)
      }

    fun cbrtC (wp : int, z : ComplexBall.t) : ComplexBall.t =
      if ComplexBall.containsZero z then ComplexBall.zero
      else
        let
          val third = RealBall.fromRational wp (Rational.make (oneI, threeI))
        in
          if BigFloat.lt (RealBall.mid (ComplexBall.re z), BigFloat.zero) then
            ComplexBall.neg (ComplexElem.powReal wp (ComplexBall.neg z, third))
          else
            ComplexElem.powReal wp (z, third)
        end

    fun cubicRootsC (wp : int, b2 : ComplexBall.t, b4 : ComplexBall.t, b6 : ComplexBall.t,
                     c4 : ComplexBall.t, c6 : ComplexBall.t) : ComplexBall.t * ComplexBall.t * ComplexBall.t =
      let
        val r4 = ComplexBall.fromInt 4
        val r2 = ComplexBall.fromInt 2
        val aCoeff = ComplexBall.divide wp (b2, r4)
        val bCoeff = ComplexBall.divide wp (b4, r2)
        val cCoeff = ComplexBall.divide wp (b6, r4)
        fun evalP x =
          let
            val x2 = ComplexBall.sqr wp x
            val x3 = ComplexBall.mul wp (x2, x)
          in
            ComplexBall.add wp (x3,
              ComplexBall.add wp (ComplexBall.mul wp (aCoeff, x2),
                ComplexBall.add wp (ComplexBall.mul wp (bCoeff, x), cCoeff)))
          end
        fun evalPPrime x =
          let
            val t1 = ComplexBall.mul wp (ComplexBall.fromInt 3, ComplexBall.sqr wp x)
            val t2 = ComplexBall.mul wp (ComplexBall.mul wp (r2, aCoeff), x)
          in
            ComplexBall.add wp (t1, ComplexBall.add wp (t2, bCoeff))
          end
        fun polish (x, steps) =
          if steps <= 0 orelse not (ComplexBall.isFinite x) then x
          else
            let
              val m = ComplexBall.rect
                (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re x)),
                 RealBall.fromBigFloat (RealBall.mid (ComplexBall.im x)))
              val fm = evalP m
              val fpx = evalPPrime x
            in
              if ComplexBall.containsZero fpx then x
              else
                let
                  val x' = ComplexBall.sub wp (m, ComplexBall.divide wp (fm, fpx))
                in
                  if not (ComplexBall.isFinite x') then x
                  else if ComplexBall.contains (x, x') then
                    if ComplexBall.relAccuracyBits x' >= wp - 4 then x'
                    else polish (x', steps - 1)
                  else if ComplexBall.overlaps (x, x') andalso
                          ComplexBall.relAccuracyBits x' > ComplexBall.relAccuracyBits x then
                    polish (x', steps - 1)
                  else x
                end
            end
        val pRed = ComplexBall.neg (ComplexBall.divide wp (c4, ComplexBall.fromInt 48))
        val qRed = ComplexBall.neg (ComplexBall.divide wp (c6, ComplexBall.fromInt 864))
        val shift = ComplexBall.divide wp (b2, ComplexBall.fromInt 12)
        val sqrtM3 = ComplexBall.rect (RealBall.zero, RealBall.sqrt wp (RealBall.fromInt 3))
        val zeta3 = ComplexBall.divide wp (ComplexBall.add wp (ComplexBall.fromInt (~1), sqrtM3), r2)
        val zeta3Sq = ComplexBall.sqr wp zeta3
        val (t1, t2, t3) =
          if ComplexBall.containsZero c4 then
            let val r0 = cbrtC (wp, ComplexBall.neg qRed)
            in (r0, ComplexBall.mul wp (r0, zeta3), ComplexBall.mul wp (r0, zeta3Sq)) end
          else
            let
              val discInner = ComplexBall.add wp (ComplexBall.sqr wp qRed,
                ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt 4, ComplexBall.powInt wp (pRed, threeI)),
                  ComplexBall.fromInt 27))
              val sd =
                if BigFloat.sign (RealBall.mid (ComplexBall.re discInner)) < 0
                   andalso RealBall.containsZero (ComplexBall.im discInner) then
                  ComplexBall.mulI (ComplexBall.sqrt wp (ComplexBall.neg discInner))
                else
                  ComplexBall.sqrt wp discInner
              val u1 = ComplexBall.divide wp (ComplexBall.add wp (ComplexBall.neg qRed, sd), r2)
              val u2 = ComplexBall.divide wp (ComplexBall.sub wp (ComplexBall.neg qRed, sd), r2)
              val u0 =
                if RealBall.ge (ComplexBall.abs wp u1, ComplexBall.abs wp u2) = RealBall.SurelyTrue
                then u1 else u2
              val r0 = cbrtC (wp, u0)
              val s0 = ComplexBall.divide wp (ComplexBall.neg pRed, ComplexBall.mul wp (ComplexBall.fromInt 3, r0))
              val x1 = ComplexBall.add wp (r0, s0)
              val x2 = ComplexBall.add wp (ComplexBall.mul wp (r0, zeta3), ComplexBall.mul wp (s0, zeta3Sq))
              val x3 = ComplexBall.add wp (ComplexBall.mul wp (r0, zeta3Sq), ComplexBall.mul wp (s0, zeta3))
            in
              (x1, x2, x3)
            end
        val e1 = polish (ComplexBall.sub wp (t1, shift), 10)
        val e2 = polish (ComplexBall.sub wp (t2, shift), 10)
        val e3 = polish (ComplexBall.sub wp (t3, shift), 10)
      in
        (e1, e2, e3)
      end

    fun sl2ReduceBasis (wp : int, w1In : ComplexBall.t, w2In : ComplexBall.t) =
      let
        fun ensurePos (w1, w2, a : IntInf.int, b : IntInf.int, c : IntInf.int, d : IntInf.int) =
          if RealBall.isNegative (ComplexBall.im (ComplexBall.divide wp (w1, w2))) then
            (ComplexBall.neg w1, w2, IntInf.~ a, IntInf.~ b, c, d)
          else (w1, w2, a, b, c, d)
        val (w10, w20, a0, b0, c0, d0) = ensurePos (w1In, w2In, oneI, zeroI, zeroI, oneI)
        fun loop (w1, w2, a : IntInf.int, b : IntInf.int, c : IntInf.int, d : IntInf.int, iter) =
          if iter > 200 then (w1, w2, a, b, c, d)
          else
            let
              val tau = ComplexBall.divide wp (w1, w2)
              val reTau = RealBall.mid (ComplexBall.re tau)
              val k = BigFloat.roundInt reTau
              val (w1', a', b') =
                if k = zeroI then (w1, a, b)
                else
                  let
                    val kc = ComplexBall.fromIntInf k
                  in
                    (ComplexBall.sub wp (w1, ComplexBall.mul wp (kc, w2)),
                     IntInf.- (a, IntInf.* (k, c)),
                     IntInf.- (b, IntInf.* (k, d)))
                  end
              val tau' = ComplexBall.divide wp (w1', w2)
              val nrm2 = ComplexBall.absSq wp tau'
            in
              if RealBall.lt (nrm2, RealBall.one) = RealBall.SurelyTrue then
                loop (ComplexBall.neg w2, w1', IntInf.~ c, IntInf.~ d, a', b', iter + 1)
              else
                (w1', w2, a', b', c, d)
            end
      in
        loop (w10, w20, a0, b0, c0, d0, 0)
      end

    fun eisensteinE2Tau (wp : int, tau : ComplexBall.t) : ComplexBall.t =
      let
        val twoPiI = ComplexBall.mulI (ComplexBall.fromRealBall (RealConst.pi wp))
        val twoPiI2 = ComplexBall.mul wp (ComplexBall.fromInt 2, twoPiI)
        val q = ComplexElem.exp wp (ComplexBall.mul wp (twoPiI2, tau))
        val terms = Int.max (35, wp div 6 + 12)
        fun sum (k, qk, acc) =
          if k > terms then acc
          else
            let
              val term = ComplexBall.divide wp
                (ComplexBall.mul wp (ComplexBall.fromInt k, qk), ComplexBall.sub wp (ComplexBall.one, qk))
              val acc' = ComplexBall.add wp (acc, term)
            in
              sum (k + 1, ComplexBall.mul wp (qk, q), acc')
            end
        val s = sum (1, q, ComplexBall.zero)
      in
        ComplexBall.sub wp (ComplexBall.one, ComplexBall.mul wp (ComplexBall.fromInt 24, s))
      end

    fun periodsAndEta (prec : int, e : curve_c) =
      let
        val wp = Int.max (prec + 96, Int.max (#prec e, 224))
        val w = #model e
        val a1 = ComplexBall.add wp (#a1 w, ComplexBall.zero)
        val a2 = ComplexBall.add wp (#a2 w, ComplexBall.zero)
        val a3 = ComplexBall.add wp (#a3 w, ComplexBall.zero)
        val a4 = ComplexBall.add wp (#a4 w, ComplexBall.zero)
        val a6 = ComplexBall.add wp (#a6 w, ComplexBall.zero)
        val b2 = ComplexBall.add wp (ComplexBall.sqr wp a1, ComplexBall.mul wp (ComplexBall.fromInt 4, a2))
        val b4 = ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromInt 2, a4), ComplexBall.mul wp (a1, a3))
        val b6 = ComplexBall.add wp (ComplexBall.sqr wp a3, ComplexBall.mul wp (ComplexBall.fromInt 4, a6))
        val c4 = ComplexBall.sub wp (ComplexBall.sqr wp b2, ComplexBall.mul wp (ComplexBall.fromInt 24, b4))
        val c6 = ComplexBall.add wp
          (ComplexBall.neg (ComplexBall.powInt wp (b2, threeI)),
           ComplexBall.sub wp (ComplexBall.mul wp (ComplexBall.fromInt 36, ComplexBall.mul wp (b2, b4)),
                               ComplexBall.mul wp (ComplexBall.fromInt 216, b6)))
        val discW = ComplexBall.divide wp
          (ComplexBall.sub wp (ComplexBall.powInt wp (c4, threeI), ComplexBall.sqr wp c6),
           ComplexBall.fromInt 1728)
        val (r1, r2, r3) = cubicRootsC (wp, b2, b4, b6, c4, c6)
        val isRealCurve =
          RealBall.containsZero (ComplexBall.im a1) andalso
          RealBall.containsZero (ComplexBall.im a2) andalso
          RealBall.containsZero (ComplexBall.im a3) andalso
          RealBall.containsZero (ComplexBall.im a4) andalso
          RealBall.containsZero (ComplexBall.im a6) andalso
          RealBall.containsZero (ComplexBall.im discW)
        val piR = RealConst.pi wp
        val piC = ComplexBall.fromRealBall piR
        val (w1, w2) =
          if isRealCurve andalso RealBall.isPositive (ComplexBall.re discW) then
            let
              fun reKey z = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid (ComplexBall.re z))
              val sorted =
                let
                  val l = [r1, r2, r3]
                  fun ins x [] = [x]
                    | ins x (y :: ys) = if reKey x > reKey y then x :: y :: ys else y :: ins x ys
                in
                  List.foldl (fn (x, a) => ins x a) [] l
                end
              val (e1, e2, e3) = case sorted of [a, b, c] => (a, b, c) | _ => (r1, r2, r3)
              val d13 = RealBall.sqrt wp (RealBall.sub wp (ComplexBall.re e1, ComplexBall.re e3))
              val d12 = RealBall.sqrt wp (RealBall.sub wp (ComplexBall.re e1, ComplexBall.re e2))
              val d23 = RealBall.sqrt wp (RealBall.sub wp (ComplexBall.re e2, ComplexBall.re e3))
              val w1R = RealBall.divide wp (piR, RealElem.agm wp (d13, d12))
              val w2I = RealBall.divide wp (piR, RealElem.agm wp (d13, d23))
            in
              (ComplexBall.fromRealBall w1R, ComplexBall.rect (RealBall.zero, RealBall.neg w2I))
            end
          else if isRealCurve andalso RealBall.isNegative (ComplexBall.re discW) then
            let
              fun absIm z = BigFloat.toReal (BigFloat.ToNearestEven, BigFloat.abs (RealBall.mid (ComplexBall.im z)))
              val sorted =
                let
                  val l = [r1, r2, r3]
                  fun ins x [] = [x]
                    | ins x (y :: ys) = if absIm x < absIm y then x :: y :: ys else y :: ins x ys
                in
                  List.foldl (fn (x, a) => ins x a) [] l
                end
              val (eRealC, eC1, eC2) = case sorted of [a, b, c] => (a, b, c) | _ => (r1, r2, r3)
              val eC =
                if RealBall.isPositive (ComplexBall.im eC1) then eC1 else eC2
              val e1R = ComplexBall.re eRealC
              val dx = RealBall.sub wp (e1R, ComplexBall.re eC)
              val dy = ComplexBall.im eC
              val dySq = RealBall.sqr wp dy
              val d = RealBall.sqrt wp (RealBall.add wp (RealBall.sqr wp dx, dySq))
              val (dPlus, dMinus) =
                if RealBall.ge (dx, RealBall.zero) = RealBall.SurelyTrue then
                  let val dp = RealBall.add wp (d, dx)
                  in (dp, RealBall.divide wp (dySq, dp)) end
                else if RealBall.isNegative dx then
                  let val dm = RealBall.sub wp (d, dx)
                  in (RealBall.divide wp (dySq, dm), dm) end
                else
                  (RealBall.add wp (d, dx), RealBall.sub wp (d, dx))
              val a0 = RealBall.mul wp (RealBall.fromInt 2, RealBall.sqrt wp d)
              val b0 = RealBall.sqrt wp (RealBall.mul wp (RealBall.fromInt 2, dPlus))
              val c0 = RealBall.sqrt wp (RealBall.mul wp (RealBall.fromInt 2, dMinus))
              val twoPi = RealBall.mul wp (RealBall.fromInt 2, piR)
              val w1R = RealBall.divide wp (twoPi, RealElem.agm wp (a0, b0))
              val w2I = RealBall.divide wp (piR, RealElem.agm wp (a0, c0))
              val w2Re = RealBall.divide wp (w1R, RealBall.fromInt 2)
            in
              (ComplexBall.fromRealBall w1R, ComplexBall.rect (w2Re, RealBall.neg w2I))
            end
          else
            let
              fun sqrtAnyC z =
                if BigFloat.sign (RealBall.mid (ComplexBall.re z)) < 0
                   andalso RealBall.containsZero (ComplexBall.im z) then
                  ComplexBall.mulI (ComplexBall.sqrt wp (ComplexBall.neg z))
                else
                  ComplexBall.sqrt wp z
              fun distR (a, b) =
                BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid (ComplexBall.abs 64 (ComplexBall.sub 64 (a, b))))
              val d12 = distR (r1, r2)
              val d13 = distR (r1, r3)
              val d23 = distR (r2, r3)
              val (p1, p2, p3) =
                if d13 >= d12 andalso d13 >= d23 then (r1, r2, r3)
                else if d12 >= d23 then (r1, r3, r2)
                else (r2, r1, r3)
              val z1 = sqrtAnyC (ComplexBall.sub wp (p1, p3))
              val z2a = sqrtAnyC (ComplexBall.sub wp (p1, p2))
              val z2 =
                if BigFloat.sign (RealBall.mid (ComplexBall.re (ComplexBall.divide wp (z2a, z1)))) < 0
                then ComplexBall.neg z2a else z2a
              val z3a = sqrtAnyC (ComplexBall.sub wp (p2, p3))
              val z3 =
                if BigFloat.sign (RealBall.mid (ComplexBall.re (ComplexBall.divide wp (z3a, z1)))) < 0
                then ComplexBall.neg z3a else z3a
              val wa = ComplexBall.divide wp (piC, ComplexElem.agm wp (z1, z2))
              val wb = ComplexBall.divide wp (ComplexBall.mulI piC, ComplexElem.agm wp (z1, z3))
              val (w1r, w2r, _, _, _, _) = sl2ReduceBasis (wp, wa, wb)
            in
              (w1r, w2r)
            end
        val area = RealBall.abs (RealBall.sub wp
          (RealBall.mul wp (ComplexBall.re w1, ComplexBall.im w2),
           RealBall.mul wp (ComplexBall.im w1, ComplexBall.re w2)))
        val (w1Red, w2Red, aM, bM, cM, dM) = sl2ReduceBasis (wp, w1, w2)
        val tauRed = ComplexBall.divide wp (w1Red, w2Red)
        val e2Val = eisensteinE2Tau (wp, tauRed)
        val piSq = ComplexBall.sqr wp piC
        val eta2Red = ComplexBall.mul wp
          (ComplexBall.divide wp (piSq, ComplexBall.mul wp (ComplexBall.fromInt 3, w2Red)), e2Val)
        val twoPiI = ComplexBall.mul wp (ComplexBall.fromInt 2, ComplexBall.mulI piC)
        val eta1Red = ComplexBall.divide wp
          (ComplexBall.sub wp (ComplexBall.mul wp (w1Red, eta2Red), twoPiI), w2Red)
        val eta1 = ComplexBall.sub wp
          (ComplexBall.mul wp (ComplexBall.fromIntInf dM, eta1Red),
           ComplexBall.mul wp (ComplexBall.fromIntInf bM, eta2Red))
        val eta2 = ComplexBall.add wp
          (ComplexBall.mul wp (ComplexBall.fromIntInf (IntInf.~ cM), eta1Red),
           ComplexBall.mul wp (ComplexBall.fromIntInf aM, eta2Red))
      in
        {omega1 = ComplexBall.add prec (w1, ComplexBall.zero),
         omega2 = ComplexBall.add prec (w2, ComplexBall.zero),
         eta1 = ComplexBall.add prec (eta1, ComplexBall.zero),
         eta2 = ComplexBall.add prec (eta2, ComplexBall.zero),
         area = RealBall.add prec (area, RealBall.zero),
         roots = (r1, r2, r3),
         w1Full = w1,
         w2Full = w2,
         eta1Full = eta1,
         eta2Full = eta2,
         w1Red = w1Red,
         w2Red = w2Red,
         tauRed = tauRed}
      end

    fun bernoulliRat (k : int) : Rational.t =
      let
        val arr = Array.array (k + 1, Rational.zero)
        fun outer m =
          if m > k then ()
          else
            let
              val () = Array.update (arr, m, Rational.make (oneI, IntInf.fromInt (m + 1)))
              fun inner j =
                if j = 0 then ()
                else
                  let
                    val diff = Rational.- (Array.sub (arr, j - 1), Array.sub (arr, j))
                  in
                    Array.update (arr, j - 1, Rational.* (Rational.fromInt j, diff));
                    inner (j - 1)
                  end
            in
              inner m;
              outer (m + 1)
            end
        val () = outer 0
      in
        Array.sub (arr, 0)
      end

    fun sigmaDivisorPow (n : int, kMinus1 : int) : IntInf.int =
      let
        fun loop (d, acc) =
          if d * d > n then acc
          else if n mod d <> 0 then loop (d + 1, acc)
          else
            let
              val q = n div d
              val dPow = powInf (IntInf.fromInt d, kMinus1)
            in
              if q = d then loop (d + 1, IntInf.+ (acc, dPow))
              else loop (d + 1, IntInf.+ (acc, IntInf.+ (dPow, powInf (IntInf.fromInt q, kMinus1))))
            end
      in
        loop (1, zeroI)
      end
  in
    fun initC (prec : int) (w : ComplexBall.t weierstrass) : curve_c =
      if prec < 1 then MathError.raiseError (MathError.Precision, "Ell.initC", "precision must be >= 1")
      else
        let
          val wp = Int.max (prec + 64, 160)
          val ctx = cFieldCtx wp
          val inv = invariantsCtx ctx w
        in
          {model = w, b2 = #b2 inv, b4 = #b4 inv, b6 = #b6 inv, b8 = #b8 inv,
           c4 = #c4 inv, c6 = #c6 inv, disc = #disc inv, jInv = #j inv, prec = prec}
        end

    fun periods (prec : int) (e : curve_c)
          : {omega1 : ComplexBall.t, omega2 : ComplexBall.t, area : RealBall.t} =
      let val p = periodsAndEta (prec, e)
      in {omega1 = #omega1 p, omega2 = #omega2 p, area = #area p} end

    fun eta (prec : int) (e : curve_c) : ComplexBall.t * ComplexBall.t =
      let val p = periodsAndEta (prec, e)
      in (#eta1 p, #eta2 p) end

    fun eisNum (prec : int) (e : curve_c, k : int, normalized : bool) : ComplexBall.t =
      if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.eisNum", "precision must be >= 1")
      else if k < 2 orelse k mod 2 <> 0 then
        MathError.raiseError (MathError.Domain, "Ell.eisNum", "weight must be an even integer >= 2")
      else if k > 500 then
        MathError.raiseError (MathError.Budget, "Ell.eisNum", "Eisenstein weight exceeds budget (500)")
      else if normalized andalso k = 4 then
        ComplexBall.divide prec (#c4 e, ComplexBall.fromInt 12)
      else if normalized andalso k = 6 then
        ComplexBall.divide prec (#c6 e, ComplexBall.fromInt 216)
      else if k = 4 then
        ComplexBall.add prec (#c4 e, ComplexBall.zero)
      else if k = 6 then
        ComplexBall.add prec (ComplexBall.neg (#c6 e), ComplexBall.zero)
      else
        let
          val wp = Int.max (prec + 64, 160)
          val p = periodsAndEta (wp, e)
        in
          if k = 2 then
            ComplexBall.divide prec
              (ComplexBall.mul wp (ComplexBall.fromInt (~12), #eta2Full p), #w2Full p)
          else
            let
              val twoPiI = ComplexBall.mul wp (ComplexBall.fromInt 2,
                ComplexBall.mulI (ComplexBall.fromRealBall (RealConst.pi wp)))
              val scale = ComplexBall.powInt wp (ComplexBall.divide wp (twoPiI, #w2Red p), IntInf.fromInt k)
              val q = ComplexElem.exp wp (ComplexBall.mul wp (twoPiI, #tauRed p))
              val bk = bernoulliRat k
              val cPref = Rational./ (Rational.fromInt (~2 * k), bk)
              val cPrefB = ComplexBall.fromRational wp cPref
              val terms = Int.max (35, (wp + 4 * k) div 6 + 12)
              fun loop (n, qn, acc) =
                if n > terms then acc
                else
                  let
                    val sigK = ComplexBall.fromIntInf (sigmaDivisorPow (n, k - 1))
                    val term = ComplexBall.mul wp (sigK, qn)
                  in
                    loop (n + 1, ComplexBall.mul wp (qn, q), ComplexBall.add wp (acc, term))
                  end
              val eK = ComplexBall.add wp (ComplexBall.one,
                ComplexBall.mul wp (cPrefB, loop (1, q, ComplexBall.zero)))
            in
              ComplexBall.mul prec (scale, eK)
            end
        end

    fun wpWithP (work : int, w2 : ComplexBall.t, tau : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
      let
        val u = ComplexBall.divide work (z, w2)
        val wp1 = SpecialBall.weierstrassP work (u, tau)
        val wpp1 = SpecialBall.weierstrassPPrime work (u, tau)
        val w2Sq = ComplexBall.sqr work w2
        val w2Cu = ComplexBall.mul work (w2Sq, w2)
      in
        (ComplexBall.divide work (wp1, w2Sq), ComplexBall.divide work (wpp1, w2Cu))
      end

    fun wp (prec : int) (e : curve_c, z : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
      let
        val work = Int.max (prec + 48, 80)
        val p = periodsAndEta (work, e)
        val (wpV, wppV) = wpWithP (work, #w2Red p, #tauRed p, z)
      in
        (ComplexBall.add prec (wpV, ComplexBall.zero), ComplexBall.add prec (wppV, ComplexBall.zero))
      end

    fun zeta (prec : int) (e : curve_c, z : ComplexBall.t) : ComplexBall.t =
      let
        val work = Int.max (prec + 48, 80)
        val p = periodsAndEta (work, e)
        val w2 = #w2Red p
        val tau = #tauRed p
        val u = ComplexBall.divide work (z, w2)
      in
        ComplexBall.divide prec (SpecialBall.weierstrassZeta work (u, tau), w2)
      end

    fun sigmaWithP (work : int, w2 : ComplexBall.t, tau : ComplexBall.t, z : ComplexBall.t) : ComplexBall.t =
      let val u = ComplexBall.divide work (z, w2)
      in ComplexBall.mul work (w2, SpecialBall.weierstrassSigma work (u, tau)) end

    fun sigma (prec : int) (e : curve_c, z : ComplexBall.t) : ComplexBall.t =
      let
        val work = Int.max (prec + 48, 80)
        val p = periodsAndEta (work, e)
        val s = sigmaWithP (work, #w2Red p, #tauRed p, z)
      in
        ComplexBall.add prec (s, ComplexBall.zero)
      end

    fun ellJ (prec : int) (tau : ComplexBall.t) : ComplexBall.t =
      if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.ellJ", "prec must be >= 1")
      else if not (ComplexBall.isFinite tau) orelse not (RealBall.isPositive (ComplexBall.im tau)) then
        MathError.raiseError (MathError.Domain, "Ell.ellJ", "Im(tau) must be strictly positive")
      else
        let
          val work = Int.max (prec + 48, 80)
          val (w1, w2, _, _, _, _) = sl2ReduceBasis (work, tau, ComplexBall.one)
          val tauRed = ComplexBall.divide work (w1, w2)
          val {g2, delta, ...} = SpecialBall.weierstrassInvariants work tauRed
          val num = ComplexBall.mul work (ComplexBall.fromInt 1728, ComplexBall.powInt work (g2, threeI))
        in
          ComplexBall.divide prec (num, delta)
        end

    fun zToPointWithP (prec : int, work : int, e : curve_c, p, z : ComplexBall.t) : ComplexBall.t point =
      let
        val w1 = #w1Full p and w2 = #w2Full p
        val m00 = ComplexBall.re w1 and m01 = ComplexBall.re w2
        val m10 = ComplexBall.im w1 and m11 = ComplexBall.im w2
        val det = RealBall.sub work (RealBall.mul work (m00, m11), RealBall.mul work (m01, m10))
        val zRe = ComplexBall.re z and zIm = ComplexBall.im z
        val aR = RealBall.divide work (RealBall.sub work (RealBall.mul work (zRe, m11), RealBall.mul work (m01, zIm)), det)
        val bR = RealBall.divide work (RealBall.sub work (RealBall.mul work (m00, zIm), RealBall.mul work (zRe, m10)), det)
        val k1 = BigFloat.roundInt (RealBall.mid aR)
        val k2 = BigFloat.roundInt (RealBall.mid bR)
        val zRed = ComplexBall.sub work (z,
          ComplexBall.add work (ComplexBall.mul work (ComplexBall.fromIntInf k1, w1),
                                ComplexBall.mul work (ComplexBall.fromIntInf k2, w2)))
        val tiny = RealBall.fromMidRad (BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt (~ (prec div 2 + 8))), Mag.zero)
      in
        if not (ComplexBall.isFinite zRed) then Inf
        else if ComplexBall.containsZero zRed orelse
                RealBall.lt (ComplexBall.abs work zRed, tiny) = RealBall.SurelyTrue then Inf
        else
          let
            val (wpV, wppV) = wpWithP (work, #w2Red p, #tauRed p, zRed)
            val w = #model e
            val x = ComplexBall.sub prec (wpV, ComplexBall.divide work (#b2 e, ComplexBall.fromInt 12))
            val y = ComplexBall.divide prec
              (ComplexBall.sub work (wppV, ComplexBall.add work (ComplexBall.mul work (#a1 w, x), #a3 w)),
               ComplexBall.fromInt 2)
          in
            Affine (x, y)
          end
      end

    fun zToPoint (prec : int) (e : curve_c, z : ComplexBall.t) : ComplexBall.t point =
      let
        val work = Int.max (prec + 48, 80)
        val p = periodsAndEta (work, e)
      in
        zToPointWithP (prec, work, e, p, z)
      end

    fun pointToZWithP (prec : int, work : int, e : curve_c, p, pt : ComplexBall.t point) : ComplexBall.t =
      case pt of
        Inf => ComplexBall.zero
      | Affine (x, y) =>
          let
            val w1 = #w1Full p and w2 = #w2Full p
            val w2Red = #w2Red p and tauRed = #tauRed p
            val (e1, e2, e3) = #roots p
            val w = #model e
            val shift = ComplexBall.divide work (#b2 e, ComplexBall.fromInt 12)
            val tVal = ComplexBall.add work (x, shift)
            val t1 = ComplexBall.add work (e1, shift)
            val t2 = ComplexBall.add work (e2, shift)
            val t3 = ComplexBall.add work (e3, shift)
            val wppTarget = ComplexBall.add work (ComplexBall.mul work (ComplexBall.fromInt 2, y),
              ComplexBall.add work (ComplexBall.mul work (#a1 w, x), #a3 w))
            val g2 = ComplexBall.divide work (#c4 e, ComplexBall.fromInt 12)

            fun reduceZ z =
              let
                val m00 = ComplexBall.re w1 and m01 = ComplexBall.re w2
                val m10 = ComplexBall.im w1 and m11 = ComplexBall.im w2
                val det = RealBall.sub work (RealBall.mul work (m00, m11), RealBall.mul work (m01, m10))
                val zRe = ComplexBall.re z and zIm = ComplexBall.im z
                val aR = RealBall.divide work (RealBall.sub work (RealBall.mul work (zRe, m11), RealBall.mul work (m01, zIm)), det)
                val bR = RealBall.divide work (RealBall.sub work (RealBall.mul work (m00, zIm), RealBall.mul work (zRe, m10)), det)
                val k1 = BigFloat.floor (RealBall.mid aR)
                val k2 = BigFloat.floor (RealBall.mid bR)
              in
                ComplexBall.sub work (z,
                  ComplexBall.add work (ComplexBall.mul work (ComplexBall.fromIntInf k1, w1),
                                        ComplexBall.mul work (ComplexBall.fromIntInf k2, w2)))
              end

            val r2 = ComplexBall.fromInt 2
            val halfW1 = ComplexBall.divide work (w1, r2)
            val halfW2 = ComplexBall.divide work (w2, r2)
            val halfW12 = ComplexBall.add work (halfW1, halfW2)

            val convTolBf = BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt (~ (Int.max (24, work - 28))))
            val midDoneBf = BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt (~ (Int.max (16, prec div 2))))
            val nearTolBf = BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt (~4))
            val wppSmall = RealBall.fromRational work (Rational.make (oneI, IntInf.fromInt 1000))
            fun cMid (z : ComplexBall.t) : ComplexBall.t =
              ComplexBall.rect
                (RealBall.fromMidRad (RealBall.mid (ComplexBall.re z), Mag.zero),
                 RealBall.fromMidRad (RealBall.mid (ComplexBall.im z), Mag.zero))

            fun ballStep (zStar : ComplexBall.t, wpS : ComplexBall.t, wppS : ComplexBall.t) : ComplexBall.t =
              let
                val dzBall =
                  if RealBall.lt (ComplexBall.abs work wppS, wppSmall) = RealBall.SurelyTrue
                  then
                    let val wpppS = ComplexBall.sub work (ComplexBall.mul work (ComplexBall.fromInt 6, ComplexBall.sqr work wpS),
                                      ComplexBall.divide work (g2, r2))
                    in ComplexBall.divide work (ComplexBall.sub work (wppS, wppTarget), wpppS) end
                  else
                    ComplexBall.divide work (ComplexBall.sub work (wpS, tVal), wppS)
              in
                if ComplexBall.isFinite dzBall then ComplexBall.sub work (zStar, dzBall) else zStar
              end

            fun tryPolish (z0 : ComplexBall.t, maxSteps : int) : ComplexBall.t * ComplexBall.t * ComplexBall.t =
              let
                fun step (z, k) =
                  let
                    val zM = cMid z
                    val (wpZ, wppZ) = wpWithP (work, w2Red, tauRed, zM)
                    val errWp = ComplexBall.abs work (ComplexBall.sub work (wpZ, tVal))
                  in
                    if k <= 0 orelse not (RealBall.isFinite errWp) orelse
                       BigFloat.lt (RealBall.mid errWp, convTolBf)
                    then (zM, wpZ, wppZ)
                    else
                      let
                        val dz =
                          if RealBall.lt (ComplexBall.abs work wppZ, wppSmall) = RealBall.SurelyTrue
                          then
                            let val wpppZ = ComplexBall.sub work (ComplexBall.mul work (ComplexBall.fromInt 6, ComplexBall.sqr work wpZ),
                                              ComplexBall.divide work (g2, r2))
                            in ComplexBall.divide work (ComplexBall.sub work (wppZ, wppTarget), wpppZ) end
                          else
                            ComplexBall.divide work (ComplexBall.sub work (wpZ, tVal), wppZ)
                      in
                        step (ComplexBall.sub work (zM, dz), k - 1)
                      end
                  end
                val (zStar, wpS, wppS) = step (z0, maxSteps)
                val zCert = ballStep (zStar, wpS, wppS)
              in
                (zCert, wpS, wppS)
              end

            val doneTol = RealBall.fromMidRad (BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt (~ (Int.max (20, work div 2 + 8)))), Mag.zero)

            fun acceptErr (wpZ : ComplexBall.t, wppZ : ComplexBall.t) : RealBall.t * bool =
              let
                val diff1 = ComplexBall.sub work (wpZ, tVal)
                val diff2 = ComplexBall.sub work (wppZ, wppTarget)
                val e1 = ComplexBall.abs work diff1
                val e2 = ComplexBall.abs work diff2
                val tot = RealBall.add work (e1, e2)
                val ok = RealBall.isFinite tot andalso
                  (RealBall.lt (tot, doneTol) = RealBall.SurelyTrue orelse
                   (ComplexBall.containsZero diff1 andalso ComplexBall.containsZero diff2 andalso
                    BigFloat.lt (RealBall.mid tot, midDoneBf)))
              in
                (tot, ok)
              end

            fun pickBetter (bestOpt, zp, err) =
              if not (RealBall.isFinite err) then bestOpt
              else
                case bestOpt of
                  NONE => SOME (zp, err)
                | SOME (_, bErr) =>
                    if BigFloat.lt (RealBall.mid err, RealBall.mid bErr) then SOME (zp, err)
                    else bestOpt

            val zRf = SpecialBall.carlsonRF work
              (ComplexBall.sub work (tVal, t1), ComplexBall.sub work (tVal, t2), ComplexBall.sub work (tVal, t3))

            (* Fast path: exploit wp(-z) = wp(z), wpp(-z) = -wpp(z) across the 4 half-period cosets *)
            fun tryBaseShifts ([], bestOpt) = (NONE, bestOpt)
              | tryBaseShifts (s :: ss, bestOpt) =
                  let
                    val sM = cMid s
                    val (wpS, wppS) = wpWithP (work, w2Red, tauRed, sM)
                    val errWp = ComplexBall.abs work (ComplexBall.sub work (wpS, tVal))
                  in
                    if not (RealBall.isFinite errWp) orelse
                       not (BigFloat.lt (RealBall.mid errWp, nearTolBf))
                    then tryBaseShifts (ss, bestOpt)
                    else
                      let
                        val dPos = ComplexBall.abs work (ComplexBall.sub work (wppS, wppTarget))
                        val dNeg = ComplexBall.abs work (ComplexBall.add work (wppS, wppTarget))
                        val usePos =
                          not (RealBall.isFinite dNeg) orelse
                          (RealBall.isFinite dPos andalso BigFloat.le (RealBall.mid dPos, RealBall.mid dNeg))
                        val zInit = if usePos then sM else ComplexBall.neg sM
                        val wppInit = if usePos then wppS else ComplexBall.neg wppS
                        val (zp, wpF, wppF) =
                          if BigFloat.lt (RealBall.mid errWp, convTolBf) then
                            (ballStep (zInit, wpS, wppInit), wpS, wppInit)
                          else
                            tryPolish (zInit, 6)
                        val (tot, ok) = acceptErr (wpF, wppF)
                      in
                        if ok then (SOME (zp, tot), bestOpt)
                        else tryBaseShifts (ss, pickBetter (bestOpt, zp, tot))
                      end
                  end

            val baseShifts =
              if ComplexBall.isFinite zRf then
                [zRf, ComplexBall.add work (zRf, halfW2),
                 ComplexBall.add work (zRf, halfW1), ComplexBall.add work (zRf, halfW12)]
              else []

            val best =
              case tryBaseShifts (baseShifts, NONE) of
                (SOME hit, _) => SOME hit
              | (NONE, best0) =>
                  let
                    val fallbacks =
                      [halfW1, halfW2, halfW12] @
                      List.concat (List.map (fn s => [s, ComplexBall.neg s]) baseShifts)
                    fun findFallback ([], bOpt) = bOpt
                      | findFallback (c :: cs, bOpt) =
                          let
                            val (zp, wpF, wppF) = tryPolish (c, 6)
                            val (tot, ok) = acceptErr (wpF, wppF)
                          in
                            if ok then SOME (zp, tot)
                            else findFallback (cs, pickBetter (bOpt, zp, tot))
                          end
                  in
                    findFallback (fallbacks, best0)
                  end
          in
            case best of
              SOME (zp, _) => ComplexBall.add prec (reduceZ zp, ComplexBall.zero)
            | NONE => ComplexBall.indeterminate
          end

    fun pointToZ (prec : int) (e : curve_c, pt : ComplexBall.t point) : ComplexBall.t =
      let
        val work = Int.max (prec + 48, 80)
        val p = periodsAndEta (work, e)
      in
        pointToZWithP (prec, work, e, p, pt)
      end

    val modelQToC = modelQToC
    val periodsAndEta = periodsAndEta
    val sigmaWithP = sigmaWithP
    val pointToZWithP = pointToZWithP
    val zToPointWithP = zToPointWithP
  end

  (* ---- Section 8: Canonical Heights, BSD, L-Series, Modular Degree, Manin Constant ---- *)

  local
    fun isPrimeBadList (n : IntInf.int) : IntInf.int list =
      let val a = IntInf.abs n in
        if a <= oneI then []
        else List.map #1 (#factors (FactorInt.factorInt a))
      end

    fun valRatInt (x : Rational.t, p : IntInf.int) : int =
      case valRat (x, p) of
        SOME v => v
      | NONE => 1000000000

    fun localHeightBadPrime (eMin : curve_q, x : Rational.t, y : Rational.t, p : IntInf.int, wp : int) : RealBall.t =
      let
        val w = #model eMin
        val a1 = #a1 w and a2 = #a2 w and a3 = #a3 w and a4 = #a4 w
        val b2 = #b2 eMin and b4 = #b4 eMin and b6 = #b6 eMin and b8 = #b8 eMin
        val c4 = #c4 eMin and disc = #disc eMin
        val x2 = Rational.* (x, x)
        val x3 = Rational.* (x2, x)
        val x4 = Rational.* (x3, x)
        val bigA = Rational.- (Rational.+ (Rational.* (Rational.fromInt 3, x2),
                                 Rational.+ (Rational.* (Rational.fromInt 2, Rational.* (a2, x)), a4)),
                               Rational.* (a1, y))
        val bigB = Rational.+ (Rational.* (Rational.fromInt 2, y), Rational.+ (Rational.* (a1, x), a3))
        val bigC = Rational.+ (Rational.* (Rational.fromInt 3, x4),
          Rational.+ (Rational.* (b2, x3),
            Rational.+ (Rational.* (Rational.fromInt 3, Rational.* (b4, x2)),
              Rational.+ (Rational.* (Rational.fromInt 3, Rational.* (b6, x)), b8))))
        val vA = valRatInt (bigA, p)
        val vB = valRatInt (bigB, p)
      in
        if vA <= 0 orelse vB <= 0 then RealBall.zero
        else
          let
            val logP = RealElem.ln wp (RealBall.fromIntInf p)
            val vC4 = valRatInt (c4, p)
            val nDisc = valRatInt (disc, p)
          in
            if vC4 = 0 then
              let
                val k = Int.min (vB, nDisc div 2)
                val coeff = Rational.make (IntInf.fromInt (~ (k * (nDisc - k))), IntInf.fromInt nDisc)
              in
                RealBall.mul wp (RealBall.fromRational wp coeff, logP)
              end
            else if not (Rational.isZero bigB) andalso valRatInt (bigC, p) >= 3 * vB then
              let val coeff = Rational.make (IntInf.fromInt (~2 * vB), threeI)
              in RealBall.mul wp (RealBall.fromRational wp coeff, logP) end
            else
              let
                val vC = valRatInt (bigC, p)
                val coeff = Rational.make (IntInf.fromInt (~vC), fourI)
              in
                RealBall.mul wp (RealBall.fromRational wp coeff, logP)
              end
          end
      end

    fun realOmega (prec : int, e : curve_q) : RealBall.t =
      let
        val wp = Int.max (prec + 64, 160)
        val eC = initC wp (modelQToC (wp, #model e))
        val {omega1, ...} = periods wp eC
        val w1R = ComplexBall.re omega1
      in
        if Rational.sign (#disc e) > 0 then
          RealBall.mul prec (RealBall.fromInt 2, w1R)
        else
          RealBall.add prec (w1R, RealBall.zero)
      end

    fun sym2ConductorAndFactors (eMin : curve_q, cond : IntInf.int)
          : IntInf.int * ((IntInf.int * int * int) list) * Rational.t =
      let
        val {factors, ...} = FactorInt.factorInt cond
        fun classify (p, fExp) =
          if fExp = 1 then (p, 2, 1, Rational.one)
          else if fExp = 2 then
            let
              val lr = localRed (eMin, p)
              val vj = valRatInt (#j eMin, p)
            in
              if vj < 0 then (p, 2, 1, Rational.one)
              else
                let val wpRatio = Rational.make (IntInf.+ (p, oneI), p)
                in (p, 2, ~(IntInf.toInt p), wpRatio) end
            end
          else
            (p, 2 * ((fExp + 1) div 2), 0, Rational.one)
        val items = List.map classify factors
        val sCond = List.foldl (fn ((p, eP, _, _), a) => IntInf.* (a, powInf (p, eP))) oneI items
        val wCorr = List.foldl (fn ((_, _, _, w), a) => Rational.* (a, w)) Rational.one items
        val apList = List.map (fn (p, _, aP, _) => (p, fExpOf (p, factors), aP)) items
        and _ = ()
      in
        (sCond, apList, wCorr)
      end
    and fExpOf (p : IntInf.int, [] : (IntInf.int * int) list) = 0
      | fExpOf (p, (q, e) :: xs) = if p = q then e else fExpOf (p, xs)
  in
    fun heightWithP (prec : int, wp : int, eMin : curve_q, chMin : Rational.t change,
                     eC : curve_c, pData, badPs : IntInf.int list, pt : Rational.t point) : RealBall.t =
      case pt of
        Inf => RealBall.zero
      | Affine _ =>
          (case orderQ (eMin, changePointCtx ratCtx (pt, chMin)) of
             SOME _ => RealBall.zero
           | NONE =>
               let val pMin = changePointCtx ratCtx (pt, chMin) in
                 case pMin of
                   Inf => RealBall.zero
                 | Affine (x, y) =>
                     let
                       val w1 = #w1Full pData and w2 = #w2Full pData
                       val e1 = #eta1Full pData and e2 = #eta2Full pData
                       val z = pointToZWithP (wp, wp, eC, pData,
                         Affine (ComplexBall.fromRational wp x, ComplexBall.fromRational wp y))
                       val m00 = ComplexBall.re w1 and m01 = ComplexBall.re w2
                       val m10 = ComplexBall.im w1 and m11 = ComplexBall.im w2
                       val det = RealBall.sub wp (RealBall.mul wp (m00, m11), RealBall.mul wp (m01, m10))
                       val zRe = ComplexBall.re z and zIm = ComplexBall.im z
                       val alpha = ComplexBall.fromRealBall (RealBall.divide wp
                         (RealBall.sub wp (RealBall.mul wp (zRe, m11), RealBall.mul wp (m01, zIm)), det))
                       val beta = ComplexBall.fromRealBall (RealBall.divide wp
                         (RealBall.sub wp (RealBall.mul wp (m00, zIm), RealBall.mul wp (zRe, m10)), det))
                       val etaZ = ComplexBall.add wp (ComplexBall.mul wp (alpha, e1), ComplexBall.mul wp (beta, e2))
                       val sigZ = sigmaWithP (wp, #w2Red pData, #tauRed pData, z)
                       val half = ComplexBall.fromRational wp (Rational.make (oneI, twoI))
                       val expTerm = ComplexElem.exp wp (ComplexBall.neg (ComplexBall.mul wp (half, ComplexBall.mul wp (z, etaZ))))
                       val thetaAbs = ComplexBall.abs wp (ComplexBall.mul wp (expTerm, sigZ))
                       val hInf = RealBall.mul wp (RealBall.fromInt (~2), RealElem.ln wp thetaAbs)
                       val d = Rational.den x
                       val logDen =
                         if d = oneI then RealBall.zero
                         else RealElem.ln wp (RealBall.fromIntInf d)
                       val hBad = List.foldl (fn (p, acc) =>
                         if IntInf.rem (d, p) = zeroI then acc
                         else RealBall.add wp (acc, localHeightBadPrime (eMin, x, y, p, wp))) RealBall.zero badPs
                     in
                       RealBall.add prec (RealBall.add wp (hInf, RealBall.add wp (logDen, hBad)), RealBall.zero)
                     end
               end)

    fun height (prec : int) (e : curve_q, pt : Rational.t point) : RealBall.t =
      if prec < 1 then MathError.raiseError (MathError.Precision, "Ell.height", "precision must be >= 1")
      else if not (isOnCurveCtx ratCtx (#model e, pt)) then
        MathError.raiseError (MathError.Domain, "Ell.height", "point not on curve")
      else
        case pt of
          Inf => RealBall.zero
        | Affine _ =>
            let
              val wp = Int.max (prec + 48, 80)
              val (eMin, ch) = minimalModel e
              val eC = initC wp (modelQToC (wp, #model eMin))
              val pData = periodsAndEta (wp, eC)
              val badPs =
              let val dAbs = IntInf.abs (Rational.num (#disc eMin)) in
                if dAbs <= oneI then [] else List.map #1 (#factors (FactorInt.factorInt dAbs))
              end
            in
              heightWithP (prec, wp, eMin, ch, eC, pData, badPs, pt)
            end

    fun bil (prec : int) (e : curve_q, p : Rational.t point, q : Rational.t point) : RealBall.t =
      if prec < 1 then MathError.raiseError (MathError.Precision, "Ell.bil", "precision must be >= 1")
      else if not (isOnCurveCtx ratCtx (#model e, p)) orelse not (isOnCurveCtx ratCtx (#model e, q)) then
        MathError.raiseError (MathError.Domain, "Ell.bil", "point not on curve")
      else
        let
          val wp = Int.max (prec + 48, 80)
          val (eMin, ch) = minimalModel e
          val eC = initC wp (modelQToC (wp, #model eMin))
          val pData = periodsAndEta (wp, eC)
          val badPs = isPrimeBadList (Rational.num (#disc eMin))
          val hpq = heightWithP (wp, wp, eMin, ch, eC, pData, badPs, addCtx ratCtx (#model e, p, q))
          val hp = heightWithP (wp, wp, eMin, ch, eC, pData, badPs, p)
          val hq = heightWithP (wp, wp, eMin, ch, eC, pData, badPs, q)
        in
          RealBall.divide prec (RealBall.sub wp (hpq, RealBall.add wp (hp, hq)), RealBall.fromInt 2)
        end

    fun heightMatrix (prec : int) (e : curve_q, pts : Rational.t point list) : BallLinAlg.real_mat =
      if prec < 1 then MathError.raiseError (MathError.Precision, "Ell.heightMatrix", "precision must be >= 1")
      else if not (List.all (fn pt => isOnCurveCtx ratCtx (#model e, pt)) pts) then
        MathError.raiseError (MathError.Domain, "Ell.heightMatrix", "point not on curve")
      else if List.null pts then BallLinAlg.realFromLists []
      else
      let
        val n = List.length pts
        val vec = Vector.fromList pts
        val wp = Int.max (prec + 48, 80)
        val (eMin, ch) = minimalModel e
        val eC = initC wp (modelQToC (wp, #model eMin))
        val pData = periodsAndEta (wp, eC)
        val badPs = isPrimeBadList (Rational.num (#disc eMin))
        val selfH = Vector.tabulate (n, fn i =>
          heightWithP (wp, wp, eMin, ch, eC, pData, badPs, Vector.sub (vec, i)))
        val arr = Array.tabulate (n, fn _ => Array.array (n, RealBall.zero))
        val () =
          List.app (fn i =>
            (Array.update (Array.sub (arr, i), i, RealBall.add prec (Vector.sub (selfH, i), RealBall.zero));
             List.app (fn j =>
               if j > i then
                 let
                   val pi = Vector.sub (vec, i) and pj = Vector.sub (vec, j)
                   val hpq = heightWithP (wp, wp, eMin, ch, eC, pData, badPs, addCtx ratCtx (#model e, pi, pj))
                   val bij = RealBall.divide prec
                     (RealBall.sub wp (hpq, RealBall.add wp (Vector.sub (selfH, i), Vector.sub (selfH, j))),
                      RealBall.fromInt 2)
                 in
                   Array.update (Array.sub (arr, i), j, bij);
                   Array.update (Array.sub (arr, j), i, bij)
                 end
               else ()) (List.tabulate (n, fn k => k)))) (List.tabulate (n, fn k => k))
        val symRows = List.tabulate (n, fn i => Array.foldr op:: [] (Array.sub (arr, i)))
      in
        BallLinAlg.realFromLists symRows
      end

    fun lSeriesSpec (e : curve_q) : LSeries.spec =
      let
        val gr = globalRed e
        val wRoot = rootNo (e, NONE)
      in
        {
          an = fn prec => fn n =>
            let val v = an (e, n)
            in Vector.map (fn c => ComplexBall.fromIntInf c) v end,
          dualAn = NONE,
          gammaShifts = [ComplexBall.zero, ComplexBall.one],
          weight = 2,
          conductor = RealBall.fromIntInf (#conductor gr),
          rootNumber = SOME (ComplexBall.fromInt wRoot),
          poles = []
        }
      end

    fun l1 (prec : int) (e : curve_q, derivOrder : int) : RealBall.t BallAnalysis.approx =
      if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.l1", "precision must be >= 1")
      else if derivOrder < 0 then
        MathError.raiseError (MathError.Domain, "Ell.l1", "derivOrder must be >= 0")
      else
        let
          val spec = lSeriesSpec e
          val box = {
            center = RealBall.one,
            halfWidth = RealBall.zero,
            tMax = RealBall.zero,
            derivOrder = derivOrder
          }
          val h = LSeries.init prec (spec, box)
          val {value, rigor} = LSeries.eval prec (h, ComplexBall.one, derivOrder)
        in
          {value = ComplexBall.re value, rigor = rigor}
        end

    fun analyticRank (prec : int) (e : curve_q, epsOpt : RealBall.t option)
          : {rank : int, leadingDeriv : RealBall.t} BallAnalysis.approx =
      if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.analyticRank", "precision must be >= 1")
      else
      let
        val spec = lSeriesSpec e
        val box = {
          center = RealBall.one,
          halfWidth = RealBall.zero,
          tMax = RealBall.zero,
          derivOrder = 4
        }
        val h = LSeries.init prec (spec, box)
        val tolOpt =
          case epsOpt of
            NONE => NONE
          | SOME eps =>
              let val b = BigFloat.toReal (BigFloat.ToNearestEven, BigFloat.abs (RealBall.mid eps))
              in if not (Real.isFinite b) orelse b <= 0.0 then NONE
                 else SOME (Int.max (8, Int.min (10000, Real.round (~ (Math.ln b / Math.ln 2.0))))) end
        val {value = {order, leadingCoeff}, rigor} = LSeries.orderZero prec (h, tolOpt)
      in
        {value = {rank = order, leadingDeriv = ComplexBall.re leadingCoeff}, rigor = rigor}
      end

    fun bsd (prec : int) (e : curve_q) : RealBall.t =
      let
        val wp = Int.max (prec + 64, 160)
        val gr = globalRed e
        val om = realOmega (wp, e)
        val cp = RealBall.fromIntInf (#tamagawaProd gr)
        val {group, ...} = torsQ e
        val tCard = RealBall.fromIntInf (AbelianGroup.order group)
        val tSq = RealBall.sqr wp tCard
      in
        RealBall.divide prec (RealBall.mul wp (om, cp), tSq)
      end

    fun rawModDegree (prec : int, e : curve_q) : RealBall.t =
      let
        val wp = Int.max (prec + 24, 64)
        val (eMin, _) = minimalModel e
        val gr = globalRed eMin
        val cond = #conductor gr
        val (sCond, badInfo, wCorr) = sym2ConductorAndFactors (eMin, cond)
        fun sym2AnVec (nMax : int) : IntInf.int vector =
          let
            val eAn = an (eMin, nMax)
            val arr = Array.array (nMax + 1, oneI)
            val isComp = Array.array (nMax + 1, false)
            fun sieve p =
              if p * p > nMax then ()
              else if Array.sub (isComp, p) then sieve (p + 1)
              else
                let fun mark m = if m > nMax then () else (Array.update (isComp, m, true); mark (m + p))
                in mark (p * p); sieve (p + 1) end
            val () = sieve 2
            fun setAt (idx, v) = Array.update (arr, idx, v)
            fun fillPrimes p =
              if p > nMax then ()
              else if Array.sub (isComp, p) then fillPrimes (p + 1)
              else
                let
                  val pInf = IntInf.fromInt p
                  val badOpt = List.find (fn (q, _, _) => q = pInf) badInfo
                  val apP = Vector.sub (eAn, p - 1)
                  val t1 = IntInf.- (IntInf.* (apP, apP), pInf)
                  val pSq = IntInf.* (pInf, pInf)
                  val pT1 = IntInf.* (pInf, t1)
                  val pCube = IntInf.* (pInf, pSq)
                  fun pows (pk, eIdx, cm2, cm1, cm0) =
                    if pk > nMax then ()
                    else
                      let
                        val aPk =
                          case badOpt of
                            SOME (_, 1, _) => oneI
                          | SOME (_, 2, aP) => powInf (IntInf.fromInt aP, eIdx)
                          | SOME _ => zeroI
                          | NONE =>
                              if eIdx = 1 then t1
                              else if eIdx = 2 then IntInf.- (IntInf.* (t1, t1), pT1)
                              else IntInf.+ (IntInf.- (IntInf.* (t1, cm0), IntInf.* (pT1, cm1)), IntInf.* (pCube, cm2))
                        val () = setAt (pk, aPk)
                        fun mult (m, idx) =
                          if idx > nMax then ()
                          else
                            (if m mod p <> 0 then setAt (idx, IntInf.* (Array.sub (arr, m), aPk)) else ();
                             mult (m + 1, idx + pk))
                      in
                        mult (1, pk);
                        if pk <= nMax div p then pows (pk * p, eIdx + 1, cm1, cm0, aPk) else ()
                      end
                in
                  pows (p, 1, zeroI, zeroI, oneI);
                  fillPrimes (p + 1)
                end
            val () = fillPrimes 2
          in
            Vector.tabulate (nMax, fn i => Array.sub (arr, i + 1))
          end
        val piR = RealConst.pi wp
        val pi32 = RealBall.mul wp (piR, RealBall.sqrt wp piR)
        val sqrtSC = RealBall.sqrt wp (RealBall.fromIntInf sCond)
        val c0B = RealBall.divide wp (RealBall.mul wp (RealBall.fromInt 2, pi32), sqrtSC)
        val k0B = RealBall.divide wp (RealBall.mul wp (RealBall.fromInt 8, pi32), sqrtSC)
        val c0Approx = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid c0B)
        val cutoff = Real.min (46.0, Real.max (28.0, real prec * 0.72))
        val uMax = Math.sqrt cutoff
        val nMax = Int.min (60000, Int.max (64, Real.ceil (cutoff * uMax / c0Approx) + 4))
        val bnVec = sym2AnVec nMax
        val nu = Int.max (48, Int.min (72, prec + 8))
        val cutoffB = RealBall.fromBigFloat (BigFloat.fromRealExact cutoff)
        val tminB = RealElem.ln wp (RealBall.divide wp (c0B, cutoffB))
        val hStep = RealBall.divide wp (RealBall.sub wp (RealElem.ln wp (RealBall.sqrt wp cutoffB), tminB),
                                     RealBall.fromInt nu)
        fun evalAt j =
          let
            val tB = RealBall.add wp (tminB, RealBall.mul wp (RealBall.fromInt j, hStep))
            val uB = RealElem.exp wp tB
            val xB = RealBall.divide wp (c0B, uB)
            val xReal = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid xB)
          in
            if xReal > cutoff + 2.0 then RealBall.zero
            else
              let
                val rB = RealElem.exp wp (RealBall.neg xB)
                val lim = Int.min (nMax, Int.max (1, Real.ceil (cutoff / xReal)))
                fun sumN (n, rn, acc1, acc2) =
                  if n > lim then (acc1, acc2)
                  else
                    let
                      val bN = Vector.sub (bnVec, n - 1)
                    in
                      if bN = zeroI then sumN (n + 1, RealBall.mul wp (rn, rB), acc1, acc2)
                      else
                        let
                          val nInf = IntInf.fromInt n
                          val term1 = RealBall.divide wp (RealBall.mul wp (RealBall.fromIntInf bN, rn), RealBall.fromIntInf nInf)
                          val term2 = RealBall.divide wp (term1, RealBall.fromIntInf nInf)
                        in
                          sumN (n + 1, RealBall.mul wp (rn, rB), RealBall.add wp (acc1, term1), RealBall.add wp (acc2, term2))
                        end
                    end
                val (s1, s2) = sumN (1, rB, RealBall.zero, RealBall.zero)
                val comb = RealBall.add wp (RealBall.mul wp (k0B, s1), RealBall.mul wp (RealBall.mul wp (RealBall.fromInt 2, uB), s2))
                val wt = RealBall.mul wp (uB, RealElem.exp wp (RealBall.neg (RealBall.sqr wp uB)))
                val halfWt = if j = 0 orelse j = nu then RealBall.mul wp (RealBall.fromRational wp (Rational.make (oneI, twoI)), wt) else wt
              in
                RealBall.mul wp (halfWt, comb)
              end
          end
        fun sumJ (j, acc) =
          if j > nu then acc else sumJ (j + 1, RealBall.add wp (acc, evalAt j))
        val lVal = RealBall.mul wp (hStep, sumJ (0, RealBall.zero))
        val cPrec = Int.max (wp + 96, 224)
        val eC = initC cPrec (modelQToC (cPrec, #model eMin))
        val {area, ...} = periods wp eC
        val num = RealBall.mul wp (RealBall.fromIntInf cond, lVal)
        val den = RealBall.mul wp (RealBall.mul wp (RealBall.fromInt 2, piR), area)
      in
        RealBall.mul wp (RealBall.divide wp (num, den), RealBall.fromRational wp wCorr)
      end

    fun findManinFromRaw (x : real) : int =
      let
        fun loop c =
          if c > 200 then 1
          else
            let
              val prod = x * real (c * c)
              val r = Real.round prod
            in
              if r >= 1 andalso Real.abs (prod - real r) < 1e~4 then c
              else loop (c + 1)
            end
      in
        loop 1
      end

    fun modDegree (prec : int) (e : curve_q) : IntInf.int * RealBall.t =
      let
        val rawDeg = rawModDegree (prec, e)
        val midRaw = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid rawDeg)
        val cManin = findManinFromRaw midRaw
        val scaled =
          if cManin = 1 then rawDeg
          else RealBall.mul (Int.max (prec + 24, 64)) (rawDeg, RealBall.fromInt (cManin * cManin))
        val degInt = IntInf.max (oneI, BigFloat.roundInt (RealBall.mid scaled))
        val err = RealBall.sub prec (scaled, RealBall.fromIntInf degInt)
      in
        (degInt, err)
      end

    fun maninConstant (e : curve_q) : IntInf.int =
      let
        val rawDeg = rawModDegree (40, e)
        val x = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid rawDeg)
      in
        IntInf.fromInt (findManinFromRaw x)
      end
  end

  (* ---- Section 9: Heegner Points & Mordell-Weil 2-Descent ---- *)

  local
    fun isSqFreeInf (n : IntInf.int) : bool =
      let val a = IntInf.abs n in
        a > zeroI andalso List.all (fn (_, e) => e = 1) (#factors (FactorInt.factorInt a))
      end

    fun isFundDisc (d : IntInf.int) : bool =
      if IntInf.>= (d, zeroI) then false
      else
        let
          val m4 = modPos (d, fourI)
        in
          if m4 = oneI then isSqFreeInf d
          else if m4 = zeroI then
            let
              val k = IntInf.quot (d, fourI)
              val mk4 = modPos (k, fourI)
            in
              (mk4 = twoI orelse mk4 = threeI) andalso isSqFreeInf k
            end
          else false
        end

    fun sqrtModPrimePow (a : IntInf.int, p : IntInf.int, k : int) : IntInf.int option =
      if k <= 0 then SOME zeroI
      else
        let
          val pk = powInf (p, k)
          val a0 = modPos (a, pk)
        in
          if a0 = zeroI then SOME zeroI
          else
            let
              val (v, u) =
                case MathBits.valuation (a0, p) of
                  SOME pair => pair
                | NONE => (0, a0)
            in
              if v >= k then SOME zeroI
              else if v mod 2 <> 0 then NONE
              else
                let
                  val h = v div 2
                  val k' = k - v
                  val yOpt =
                    if p = twoI then
                      if k' = 1 then SOME oneI
                      else if k' = 2 then
                        if modPos (u, fourI) = oneI then SOME oneI else NONE
                      else if modPos (u, eightI) <> oneI then NONE
                      else
                        let
                          fun lift2 (cur, e, halfM, nxtM) =
                            if e >= k' then SOME cur
                            else
                              let
                                val cur' =
                                  if IntInf.rem (IntInf.- (IntInf.* (cur, cur), u), nxtM) = zeroI then cur
                                  else IntInf.+ (cur, halfM)
                              in
                                lift2 (cur', e + 1, IntInf.* (halfM, twoI), IntInf.* (nxtM, twoI))
                              end
                        in
                          lift2 (oneI, 3, fourI, IntInf.fromInt 16)
                        end
                    else
                      (case sqrtModP (u, p) of
                         NONE => NONE
                       | SOME r0 =>
                           let
                             fun liftOdd (cur, curM, e) =
                               if e >= k' then SOME cur
                               else
                                 let
                                   val nxtM = IntInf.* (curM, p)
                                   val inv2r = invModP ("sqrtModPrimePow", IntInf.* (twoI, cur), p)
                                   val fVal = IntInf.quot (IntInf.- (IntInf.* (cur, cur), u), curM)
                                   val t = modPos (IntInf.* (IntInf.~ fVal, inv2r), p)
                                 in
                                   liftOdd (modPos (IntInf.+ (cur, IntInf.* (t, curM)), nxtM), nxtM, e + 1)
                                 end
                           in
                             liftOdd (r0, p, 1)
                           end)
                in
                  case yOpt of
                    NONE => NONE
                  | SOME y => SOME (modPos (IntInf.* (y, powInf (p, h)), pk))
                end
            end
        end

    fun sqrtMod4N (d : IntInf.int, n : IntInf.int) : IntInf.int option =
      let
        val fourN = IntInf.* (fourI, n)
        val {factors, ...} = FactorInt.factorInt fourN
        fun solveAll [] curA curM = SOME (modPos (curA, fourN))
          | solveAll ((p, k) :: rest) curA curM =
              case sqrtModPrimePow (d, p, k) of
                NONE => NONE
              | SOME rp =>
                  let val pm = powInf (p, k) in
                    case crtPair (curA, curM, rp, pm) of
                      NONE => NONE
                    | SOME (a', m') => solveAll rest a' m'
                  end
      in
        solveAll factors zeroI oneI
      end

    fun reducedQuadForms (d : IntInf.int) : (IntInf.int * IntInf.int * IntInf.int) list =
      let
        val absD = IntInf.abs d
        val maxA = (#1 o MathBits.sqrtInt) (IntInf.quot (absD, threeI))
        fun loopA (a, acc) =
          if IntInf.> (a, maxA) then List.rev acc
          else
            let
              val fourA = IntInf.* (fourI, a)
              fun loopB (b, accB) =
                if IntInf.> (b, a) then accB
                else
                  let
                    val num = IntInf.- (IntInf.* (b, b), d)
                    val (c, r) = IntInf.quotRem (num, fourA)
                  in
                    if r <> zeroI then loopB (IntInf.+ (b, oneI), accB)
                    else if IntInf.< (c, a) then loopB (IntInf.+ (b, oneI), accB)
                    else if b = IntInf.~ a orelse (a = c andalso IntInf.< (b, zeroI)) then
                      loopB (IntInf.+ (b, oneI), accB)
                    else if FactorInt.gcd (a, FactorInt.gcd (IntInf.abs b, c)) <> oneI then
                      loopB (IntInf.+ (b, oneI), accB)
                    else loopB (IntInf.+ (b, oneI), (a, b, c) :: accB)
                  end
            in
              loopA (IntInf.+ (a, oneI), loopB (IntInf.~ a, acc))
            end
      in
        loopA (oneI, [])
      end

    fun bestRatFromReal (xBf : BigFloat.t, maxDen : IntInf.int) : Rational.t list =
      if not (BigFloat.isFinite xBf) then []
      else
      let
        fun cf (v, p0, q0, p1, q1, steps, acc) =
          if steps <= 0 then List.rev acc
          else
            let
              val ai = BigFloat.floor v
              val p2 = IntInf.+ (IntInf.* (ai, p1), p0)
              val q2 = IntInf.+ (IntInf.* (ai, q1), q0)
            in
              if IntInf.> (q2, maxDen) then List.rev acc
              else
                let
                  val frac = BigFloat.sub (128, BigFloat.ToNearestEven, v, BigFloat.fromIntInf ai)
                  val acc' = if q2 > zeroI then Rational.make (p2, q2) :: acc else acc
                in
                  if BigFloat.isZero frac then List.rev acc'
                  else
                    let
                      val absF = BigFloat.abs frac
                    in
                      if BigFloat.lt (absF, BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt ~80))
                      then List.rev acc'
                      else cf (BigFloat.divide (128, BigFloat.ToNearestEven, BigFloat.one, frac), p1, q1, p2, q2, steps - 1, acc')
                    end
                end
            end
      in
        cf (xBf, zeroI, oneI, oneI, zeroI, 24, [])
      end
  in
    fun heegnerTwist (e : curve_q, discBound : IntInf.int option) : IntInf.int =
      let
        val gr = globalRed e
        val cond = #conductor gr
        val {factors, ...} = FactorInt.factorInt cond
        val ps = List.map #1 factors
        val maxAbsD = case discBound of SOME b => IntInf.abs b | NONE => IntInf.fromInt 10000
        fun passesHeegner d =
          isFundDisc d andalso
          FactorInt.gcd (IntInf.abs d, IntInf.* (twoI, cond)) = oneI andalso
          List.all (fn p => ArithFn.kronecker (d, p) = 1) ps
        fun lTwistNonZero d =
          let
            val tw = twist (e, d)
            val lRes = l1 64 (tw, 0)
            val v = RealBall.mid (#value lRes)
          in
            BigFloat.gt (BigFloat.abs v, BigFloat.mul2Exp (BigFloat.one, IntInf.fromInt ~20))
          end
        fun search (absD, fallback) =
          if IntInf.> (absD, maxAbsD) then
            case fallback of
              SOME d0 => d0
            | NONE => MathError.raiseError (MathError.Domain, "Ell.heegnerTwist", "no Heegner discriminant in bound")
          else
            let val d = IntInf.~ absD in
              if passesHeegner d then
                if lTwistNonZero d then d
                else search (IntInf.+ (absD, oneI), case fallback of NONE => SOME d | s => s)
              else search (IntInf.+ (absD, oneI), fallback)
            end
      in
        search (threeI, NONE)
      end

    fun heegner (prec : int) (e : curve_q) : Rational.t point =
      if rootNo (e, NONE) <> ~1 then
        MathError.raiseError (MathError.Domain, "Ell.heegner", "curve must have root number -1")
      else
        let
          val (eMin, chMin) = minimalModel e
          val cond = #conductor (globalRed eMin)
          val wp = Int.max (prec + 64, 128)
          val eC = initC wp (modelQToC (wp, #model eMin))
          val pData = periodsAndEta (wp, eC)
          val w1 = #w1Full pData and w2 = #w2Full pData
          val r2C = ComplexBall.fromInt 2
          val halfW1 = ComplexBall.divide wp (w1, r2C)
          val halfW2 = ComplexBall.divide wp (w2, r2C)
          val halfW12 = ComplexBall.add wp (halfW1, halfW2)

          fun tryCandidate (zCand : ComplexBall.t) : Rational.t point option =
            let
              val shifts = [ComplexBall.zero, halfW2, halfW1, halfW12]
              val mults = [1, 2, 3, 4]
              fun checkZ z =
                case zToPointWithP (wp, wp, eC, pData, z) of
                  Inf => NONE
                | Affine (xC, _) =>
                    let
                      val xs = bestRatFromReal (RealBall.mid (ComplexBall.re xC), IntInf.fromInt 100000000)
                      fun pick [] = NONE
                        | pick (xr :: rest) =
                            let
                              val ys = ordinateQ (eMin, xr)
                            in
                              case List.find (fn y =>
                                case orderQ (eMin, Affine (xr, y)) of SOME _ => false | NONE => true) ys of
                                SOME yr => SOME (Affine (xr, yr))
                              | NONE => pick rest
                            end
                    in
                      pick xs
                    end
              fun tryMult [] = NONE
                | tryMult (k :: ks) =
                    let
                      val zk = ComplexBall.divide wp (zCand, ComplexBall.fromInt k)
                      fun tryShift [] = tryMult ks
                        | tryShift (sh :: shs) =
                            case checkZ (ComplexBall.add wp (zk, sh)) of
                              SOME pt => SOME pt
                            | NONE => tryShift shs
                    in
                      tryShift shifts
                    end
            in
              tryMult mults
            end

          val dStart = heegnerTwist (eMin, SOME (IntInf.fromInt 5000))
          fun tryDisc d =
            case sqrtMod4N (d, cond) of
              NONE => NONE
            | SOME beta =>
                let
                  val forms = reducedQuadForms d
                  val piR = RealConst.pi wp
                  val twoPiI = ComplexBall.mul wp (ComplexBall.fromInt 2, ComplexBall.mulI (ComplexBall.fromRealBall piR))
                  val sqrtD = ComplexBall.rect (RealBall.zero, RealBall.sqrt wp (RealBall.fromIntInf (IntInf.abs d)))
                  val condC = ComplexBall.fromIntInf cond

                  fun formPoint (a, b, c) =
                    let
                      fun findCoprime (u, v) =
                        if u > 200 then (oneI, zeroI)
                        else if v > 20 then findCoprime (u + 1, 0)
                        else
                          let
                            val ui = IntInf.fromInt u and vi = IntInf.fromInt v
                            val qv = IntInf.+ (IntInf.* (a, IntInf.* (ui, ui)),
                              IntInf.+ (IntInf.* (b, IntInf.* (ui, vi)), IntInf.* (c, IntInf.* (vi, vi))))
                          in
                            if FactorInt.gcd (ui, vi) = oneI andalso FactorInt.gcd (IntInf.abs qv, cond) = oneI
                            then (ui, vi)
                            else findCoprime (u, v + 1)
                          end
                      val (u0, v0) = findCoprime (1, 0)
                      val {u = qq, v = vvNeg, ...} = extGcdInf (u0, v0)
                      val p0 = IntInf.~ vvNeg and q0 = qq
                      val a0 = IntInf.+ (IntInf.* (a, IntInf.* (u0, u0)),
                        IntInf.+ (IntInf.* (b, IntInf.* (u0, v0)), IntInf.* (c, IntInf.* (v0, v0))))
                      val b0 = IntInf.+ (IntInf.* (twoI, IntInf.* (a, IntInf.* (u0, p0))),
                        IntInf.+ (IntInf.* (b, IntInf.+ (IntInf.* (u0, q0), IntInf.* (v0, p0))),
                                  IntInf.* (twoI, IntInf.* (c, IntInf.* (v0, q0)))))
                      val rhs = IntInf.quot (IntInf.- (IntInf.~ beta, b0), twoI)
                      val k = modPos (IntInf.* (rhs, invModP ("Ell.heegner", a0, cond)), cond)
                      val b1 = IntInf.+ (b0, IntInf.* (twoI, IntInf.* (a0, k)))
                      val c1 = IntInf.quot (IntInf.- (IntInf.* (b1, b1), d), IntInf.* (fourI, a0))
                      val ai = c1 and bi = IntInf.~ b1
                      val tau = ComplexBall.divide wp (ComplexBall.add wp (ComplexBall.fromIntInf (IntInf.~ bi), sqrtD),
                        ComplexBall.fromIntInf (IntInf.* (twoI, ai)))
                      val wtau = ComplexBall.divide wp (ComplexBall.neg ComplexBall.one,
                        ComplexBall.mul wp (condC, tau))
                      val tBest =
                        if BigFloat.gt (RealBall.mid (ComplexBall.im wtau), RealBall.mid (ComplexBall.im tau))
                        then wtau else tau
                      val imT = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid (ComplexBall.im tBest))
                      val mTerms = Int.max (450, Int.min (3500, Real.ceil (real wp * 0.72 / (6.28318 * imT))))
                      val anVec = an (eMin, mTerms)
                      (* Block-Horner summation so L1(|q^B|) < 1 and errors never amplify *)
                      val bSize = Int.max (1, Real.ceil (0.9 / (6.28318 * imT)))
                      val twoPiIT = ComplexBall.mul wp (twoPiI, tBest)
                      val qPows = Vector.tabulate (bSize, fn kIdx =>
                        if kIdx = 0 then ComplexBall.one
                        else ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.fromInt kIdx, twoPiIT)))
                      val qBlock = ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.fromInt bSize, twoPiIT))
                      val numBlocks = (mTerms + bSize) div bSize
                      fun sumBlock (blkIdx, accOuter) =
                        if blkIdx < 0 then accOuter
                        else
                          let
                            val baseIdx = blkIdx * bSize
                            fun inner (kIdx, accInner) =
                              if kIdx >= bSize then accInner
                              else
                                let
                                  val nIdx = baseIdx + kIdx
                                in
                                  if nIdx <= 0 orelse nIdx > mTerms then inner (kIdx + 1, accInner)
                                  else
                                    let val cN = Vector.sub (anVec, nIdx - 1) in
                                      if cN = zeroI then inner (kIdx + 1, accInner)
                                      else
                                        let
                                          val term = ComplexBall.mul wp
                                            (ComplexBall.fromRational wp (Rational.make (cN, IntInf.fromInt nIdx)),
                                             Vector.sub (qPows, kIdx))
                                        in
                                          inner (kIdx + 1, ComplexBall.add wp (accInner, term))
                                        end
                                    end
                                end
                            val blkSum = inner (0, ComplexBall.zero)
                          in
                            sumBlock (blkIdx - 1, ComplexBall.add wp (blkSum, ComplexBall.mul wp (accOuter, qBlock)))
                          end
                    in
                      sumBlock (numBlocks - 1, ComplexBall.zero)
                    end

                  val zH = List.foldl (fn (f, acc) => ComplexBall.add wp (acc, formPoint f)) ComplexBall.zero forms
                  val z2Re = ComplexBall.fromRealBall (RealBall.mul wp (RealBall.fromInt 2, ComplexBall.re zH))
                in
                  case tryCandidate z2Re of
                    SOME pt => SOME pt
                  | NONE => tryCandidate zH
                end
        in
          case tryDisc dStart of
            SOME pt =>
              let
                fun divPrimes (cur, []) = cur
                  | divPrimes (cur, ell :: rest) =
                      let
                        val tooBig =
                          case cur of
                            Inf => false
                          | Affine (x, _) =>
                              IntInf.> (IntInf.abs (Rational.num x), IntInf.fromInt 1000000000) orelse
                              IntInf.> (Rational.den x, IntInf.fromInt 1000000000)
                      in
                        if tooBig then cur
                        else
                          case isDivisible (eMin, cur, ell) of
                            SOME nxt => divPrimes (nxt, ell :: rest)
                          | NONE => divPrimes (cur, rest)
                      end
                val resPt = divPrimes (pt, [2, 3])
              in
                changePointInvCtx ratCtx (resPt, chMin)
              end
          | NONE => MathError.raiseError (MathError.Domain, "Ell.heegner", "Heegner point search failed")
        end
  end

  local
    fun quarticToCurvePoint (e : curve_q, quartic : IntPoly.t, x0 : Rational.t, y0 : Rational.t)
          : Rational.t point option =
      let
        val a = Rational.fromIntInf (IntPoly.coeff (quartic, 4))
        val b = Rational.fromIntInf (IntPoly.coeff (quartic, 3))
        val c = Rational.fromIntInf (IntPoly.coeff (quartic, 2))
        val d = Rational.fromIntInf (IntPoly.coeff (quartic, 1))
        val f = Rational.fromIntInf (IntPoly.coeff (quartic, 0))
        val r2 = Rational.fromInt 2
        val r3 = Rational.fromInt 3
        val r4 = Rational.fromInt 4
        val r6 = Rational.fromInt 6
        val r8 = Rational.fromInt 8
        val r9 = Rational.fromInt 9
        val r12 = Rational.fromInt 12
        val r27 = Rational.fromInt 27
        val r72 = Rational.fromInt 72
        val bigI = Rational.+ (Rational.- (Rational.* (r12, Rational.* (a, f)),
                                           Rational.* (r3, Rational.* (b, d))),
                               Rational.* (c, c))
        val bigJ = Rational.- (Rational.+ (Rational.* (r72, Rational.* (a, Rational.* (c, f))),
                                           Rational.* (r9, Rational.* (b, Rational.* (c, d)))),
                               Rational.+ (Rational.* (r27, Rational.* (a, Rational.* (d, d))),
                                 Rational.+ (Rational.* (r27, Rational.* (Rational.* (b, b), f)),
                                             Rational.* (r2, Rational.* (c, Rational.* (c, c))))))
        val wJac = {
          a1 = Rational.zero, a2 = Rational.zero, a3 = Rational.zero,
          a4 = Rational.* (Rational.fromInt (~27), bigI),
          a6 = Rational.* (Rational.fromInt (~27), bigJ)
        }
        val eJac = initQ {model = wJac, prec = #prec e}
      in
        if Rational.isZero y0 then
          (* Root of g(x): maps to 2-torsion or check via isIsomQ *)
          (case isIsomQ (eJac, e) of
             NONE => NONE
           | SOME _ =>
               let
                 val t2s = List.filter (fn pt => pt <> Inf) (#gens (torsQ e))
               in
                 case List.find (fn pt => mulCtx ratCtx (#model e, pt, twoI) = Inf) t2s of
                   SOME t2 => SOME t2
                 | NONE => NONE
               end)
        else
          let
            val h4 = Rational.- (Rational.* (r8, Rational.* (a, c)), Rational.* (r3, Rational.* (b, b)))
            val h3 = Rational.* (r4, Rational.- (Rational.* (r12, Rational.* (a, d)), Rational.* (r2, Rational.* (b, c))))
            val h2 = Rational.+ (Rational.* (Rational.fromInt 48, Rational.* (a, f)),
                       Rational.- (Rational.* (r6, Rational.* (b, d)), Rational.* (r4, Rational.* (c, c))))
            val h1 = Rational.* (r4, Rational.- (Rational.* (r12, Rational.* (b, f)), Rational.* (r2, Rational.* (c, d))))
            val h0 = Rational.- (Rational.* (r8, Rational.* (c, f)), Rational.* (r3, Rational.* (d, d)))
            fun evalQ4 (q4, q3, q2, q1, q0) x =
              Rational.+ (Rational.* (q4, Rational.* (x, Rational.* (x, Rational.* (x, x)))),
                Rational.+ (Rational.* (q3, Rational.* (x, Rational.* (x, x))),
                  Rational.+ (Rational.* (q2, Rational.* (x, x)),
                    Rational.+ (Rational.* (q1, x), q0))))
            val gx = evalQ4 (a, b, c, d, f) x0
            val hx = evalQ4 (h4, h3, h2, h1, h0) x0
            val gxPrime = Rational.+ (Rational.* (r4, Rational.* (a, Rational.* (x0, Rational.* (x0, x0)))),
              Rational.+ (Rational.* (r3, Rational.* (b, Rational.* (x0, x0))),
                Rational.+ (Rational.* (r2, Rational.* (c, x0)), d)))
            val gzPrime = Rational.+ (Rational.* (b, Rational.* (x0, Rational.* (x0, x0))),
              Rational.+ (Rational.* (r2, Rational.* (c, Rational.* (x0, x0))),
                Rational.+ (Rational.* (r3, Rational.* (d, x0)), Rational.* (r4, f))))
            val hxPrime = Rational.+ (Rational.* (r4, Rational.* (h4, Rational.* (x0, Rational.* (x0, x0)))),
              Rational.+ (Rational.* (r3, Rational.* (h3, Rational.* (x0, x0))),
                Rational.+ (Rational.* (r2, Rational.* (h2, x0)), h1)))
            val hzPrime = Rational.+ (Rational.* (h3, Rational.* (x0, Rational.* (x0, x0))),
              Rational.+ (Rational.* (r2, Rational.* (h2, Rational.* (x0, x0))),
                Rational.+ (Rational.* (r3, Rational.* (h1, x0)), Rational.* (r4, h0))))
            val gCov = Rational.- (Rational.* (gxPrime, hzPrime), Rational.* (gzPrime, hxPrime))
            val _ = gCov
            val xE = Rational./ (Rational.* (Rational.fromInt 3, hx), gx)
            val yE = Rational./ (Rational.* (Rational.fromInt (~27), gCov), Rational.* (r4, Rational.* (gx, y0)))
            val pJ = Affine (Rational.* (Rational.fromInt 3, xE), Rational.* (Rational.fromInt 3, yE))
          in
            case isIsomQ (eJac, e) of
              NONE => NONE
            | SOME ch =>
                let
                  fun tryPt pt =
                    if isOnCurveCtx ratCtx (#model eJac, pt) then
                      let val mapped = changePointCtx ratCtx (pt, ch)
                      in if isOnCurveCtx ratCtx (#model e, mapped) then SOME mapped else NONE end
                    else NONE
                in
                  case tryPt pJ of
                    SOME res => SOME res
                  | NONE =>
                      let
                        val xCand = Rational./ (Rational.* (Rational.fromInt (~3), hx), Rational.* (r4, gx))
                        val ys = ordinateQ (eJac, xCand)
                      in
                        case ys of
                          yj :: _ => tryPt (Affine (xCand, yj))
                        | [] => NONE
                      end
                end
          end
      end

    fun ratPoints (e : curve_q, heightBound : IntInf.int) : Rational.t point list =
      if IntInf.< (heightBound, zeroI) then []
      else if IntInf.> (heightBound, IntInf.fromInt 1000000) then
        MathError.raiseError (MathError.Budget, "Ell.ratPoints", "heightBound exceeds search budget (1000000)")
      else
        let
          val w = #model e
          val a1 = #a1 w and a2 = #a2 w and a3 = #a3 w and a4 = #a4 w and a6 = #a6 w
          val b2 = #b2 e and b4 = #b4 e and b6 = #b6 e
          val maxD = IntInf.toInt ((#1 o MathBits.sqrtInt) heightBound)
          val maxU = IntInf.toInt heightBound
          val dCommon = List.foldl (fn (q, a) =>
            IntInf.quot (IntInf.* (a, Rational.den q), FactorInt.gcd (a, Rational.den q)))
            oneI [a1, a2, a3, a4, a6]
          val badDenPrimes =
            if dCommon = oneI then []
            else List.map #1 (#factors (FactorInt.factorInt dCommon))
          fun canHaveDen (denInf : IntInf.int) : bool =
            if dCommon = oneI then Option.isSome (MathBits.isSquare denInf)
            else
              let
                val remD = List.foldl (fn (pr, cur) =>
                  let fun strip q = if IntInf.rem (q, pr) = zeroI then strip (IntInf.quot (q, pr)) else q
                  in strip cur end) denInf badDenPrimes
              in
                Option.isSome (MathBits.isSquare remD)
              end
          val primes = [3, 5, 7, 11, 13]
          val sqTab = List.map (fn p =>
            let val arr = Array.array (p, false)
                fun fill i = if i >= p then () else (Array.update (arr, (i * i) mod p, true); fill (i + 1))
            in fill 0; (p, arr) end) primes
          val modCoefs = List.map (fn (p, arr) =>
            let val pi = IntInf.fromInt p
                val m2 = modPos (IntInf.* (Rational.num (Rational.* (Rational.fromIntInf dCommon, b2)),
                  invModP ("ratPoints", Rational.den (Rational.* (Rational.fromIntInf dCommon, b2)), pi)), pi)
                val m4 = modPos (IntInf.* (Rational.num (Rational.* (Rational.fromIntInf dCommon, Rational.* (Rational.fromInt 2, b4))),
                  invModP ("ratPoints", Rational.den (Rational.* (Rational.fromIntInf dCommon, Rational.* (Rational.fromInt 2, b4))), pi)), pi)
                val m6 = modPos (IntInf.* (Rational.num (Rational.* (Rational.fromIntInf dCommon, b6)),
                  invModP ("ratPoints", Rational.den (Rational.* (Rational.fromIntInf dCommon, b6)), pi)), pi)
                val dc = modPos (dCommon, pi)
            in (p, IntInf.toInt dc, IntInf.toInt m2, IntInf.toInt m4, IntInf.toInt m6, arr) end)
            (List.filter (fn (p, _) => IntInf.rem (dCommon, IntInf.fromInt p) <> zeroI) sqTab)

          fun passesSieve (u, denVal) =
            List.all (fn (p, dc, c2, c4, c6, arr) =>
              let
                val uP = ((u mod p) + p) mod p
                val dP = ((denVal mod p) + p) mod p
                val d2P = (dP * dP) mod p
                val d3P = (d2P * dP) mod p
                val d4P = (d2P * d2P) mod p
                (* Even-power homogenization: dc^2 * den^4 * (4 x^3 + b2 x^2 + 2 b4 x + b6) is always a square mod p *)
                val rhs = (4 * dc * ((uP * uP * uP * dP) mod p) + c2 * ((uP * uP * d2P) mod p) +
                           c4 * ((uP * d3P) mod p) + c6 * d4P) mod p
                val prod = (dc * rhs) mod p
              in
                Array.sub (arr, prod)
              end) modCoefs

          val acc = ref ([] : Rational.t point list)
          fun searchForDen (denVal : int) =
            let
              val denInf = IntInf.fromInt denVal
              fun searchU u =
                if u > maxU then ()
                else
                  let
                    val uInf = IntInf.fromInt u
                  in
                    if (denVal = 1 orelse FactorInt.gcd (IntInf.abs uInf, denInf) = oneI)
                       andalso passesSieve (u, denVal)
                    then
                      let
                        val xr = Rational.make (uInf, denInf)
                        val ys = ordinateQ (e, xr)
                        val () = List.app (fn y => acc := Affine (xr, y) :: !acc) ys
                      in
                        searchU (u + 1)
                      end
                    else searchU (u + 1)
                  end
            in
              searchU (~maxU)
            end
          val () =
            if dCommon = oneI then
              let
                fun searchD d =
                  if d > maxD then ()
                  else (searchForDen (d * d); searchD (d + 1))
              in
                searchD 1
              end
            else
              let
                fun searchDen denVal =
                  if denVal > maxU then ()
                  else
                    (if canHaveDen (IntInf.fromInt denVal) then searchForDen denVal else ();
                     searchDen (denVal + 1))
              in
                searchDen 1
              end
        in
          List.rev (!acc)
        end

    fun twoCover (e : curve_q, quartic : IntPoly.t) : Rational.t point option =
      if IntPoly.degree quartic < 3 orelse IntPoly.degree quartic > 4 then
        MathError.raiseError (MathError.Domain, "Ell.twoCover", "quartic must have degree 3 or 4")
      else
      let
        val c4 = IntPoly.coeff (quartic, 4)
        val c3 = IntPoly.coeff (quartic, 3)
        val c2 = IntPoly.coeff (quartic, 2)
        val c1 = IntPoly.coeff (quartic, 1)
        val c0 = IntPoly.coeff (quartic, 0)
        fun evalHomog (u, v) =
          let
            val u2 = IntInf.* (u, u) and v2 = IntInf.* (v, v)
            val u3 = IntInf.* (u2, u) and v3 = IntInf.* (v2, v)
            val u4 = IntInf.* (u3, u) and v4 = IntInf.* (v3, v)
          in
            IntInf.+ (IntInf.* (c4, u4),
              IntInf.+ (IntInf.* (c3, IntInf.* (u3, v)),
                IntInf.+ (IntInf.* (c2, IntInf.* (u2, v2)),
                  IntInf.+ (IntInf.* (c1, IntInf.* (u, v3)), IntInf.* (c0, v4)))))
          end
        fun searchV (v, maxB) =
          if v > maxB then NONE
          else
            let
              val vi = IntInf.fromInt v
              fun searchU u =
                if u > maxB then searchV (v + 1, maxB)
                else
                  let val ui = IntInf.fromInt u in
                    if FactorInt.gcd (IntInf.abs ui, vi) = oneI then
                      let val valH = evalHomog (ui, vi) in
                        if IntInf.>= (valH, zeroI) then
                          case MathBits.isSquare valH of
                            SOME s =>
                              let
                                val xr = Rational.make (ui, vi)
                                val yr = Rational.make (s, IntInf.* (vi, vi))
                              in
                                case quarticToCurvePoint (e, quartic, xr, yr) of
                                  SOME pt => SOME pt
                                | NONE => searchU (u + 1)
                              end
                          | NONE => searchU (u + 1)
                        else searchU (u + 1)
                      end
                    else searchU (u + 1)
                  end
            in
              searchU (~maxB)
            end
      in
        searchV (1, 150)
      end

    (* Compute 2-isogeny Selmer upper bound when E has a rational 2-torsion point,
       or Bnf 2-Selmer bound over cubic field when E(Q)[2] = 0 *)
    fun computeSelmer2Upper (eMin : curve_q, wInt : Rational.t weierstrass) : int * Rational.t point list =
      let
        val tors = #gens (torsQ eMin)
        val allTorsPts =
          let
            fun gen ([], acc) = acc
              | gen (g :: gs, acc) =
                  let
                    fun addPow (b, cur, a) =
                      if cur = b then a
                      else addPow (b, addCtx ratCtx (#model eMin, cur, g), cur :: a)
                  in
                    gen (gs, List.concat (List.map (fn b =>
                      addPow (b, addCtx ratCtx (#model eMin, b, g), [b])) acc))
                  end
          in
            gen (tors, [Inf])
          end
        val twoTors = List.mapPartial (fn pt =>
          case pt of
            Affine xy => if mulCtx ratCtx (#model eMin, pt, twoI) = Inf then SOME xy else NONE
          | Inf => NONE) allTorsPts
      in
        case twoTors of
          (x0, y0) :: _ =>
            let
              (* Transform E_min so (x0, y0) -> (0, 0) on y^2 = x*(x^2 + a x + b) *)
              val a1 = #a1 wInt and a2 = #a2 wInt and a3 = #a3 wInt
              val sVal = Rational.~ (Rational./ (a1, Rational.fromInt 2))
              val tVal = Rational.~ (Rational./ (Rational.+ (Rational.* (a1, x0), a3), Rational.fromInt 2))
              val chShift = {u = Rational.one, r = x0, s = sVal, t = tVal}
              val w2 = changeCurveCtx ratCtx (wInt, chShift)
              (* On w2, a1=0, a3=0, a6=0; compute minimal positive integer u so a2*u^2 and a4*u^4 are integers *)
              val uScaleInt =
                let
                  val d2 = Rational.den (#a2 w2)
                  val d4 = Rational.den (#a4 w2)
                  val dProd = IntInf.* (d2, d4)
                in
                  if dProd = oneI then oneI
                  else
                    let
                      val ps = List.map #1 (#factors (FactorInt.factorInt dProd))
                      fun vpOf (n, p) = case MathBits.valuation (n, p) of SOME (v, _) => v | NONE => 0
                    in
                      List.foldl (fn (p, acc) =>
                        let
                          val e2 = (vpOf (d2, p) + 1) div 2
                          val e4 = (vpOf (d4, p) + 3) div 4
                        in
                          IntInf.* (acc, powInf (p, Int.max (e2, e4)))
                        end) oneI ps
                    end
                end
              val uScale = Rational.fromIntInf uScaleInt
              val invU = Rational./ (Rational.one, uScale)
              val chInt = changeComposeCtx ratCtx (chShift,
                {u = invU, r = Rational.zero, s = Rational.zero, t = Rational.zero})
              val wShort = changeCurveCtx ratCtx (wInt, chInt)
              val bigA = Rational.num (#a2 wShort)
              val bigB = Rational.num (#a4 wShort)
              val bigA' = IntInf.* (IntInf.fromInt (~2), bigA)
              val bigB' = IntInf.- (IntInf.* (bigA, bigA), IntInf.* (fourI, bigB))

              fun squarefreeDivs (n : IntInf.int) : IntInf.int list =
                let
                  val {factors, ...} = FactorInt.factorInt (IntInf.abs n)
                  val ps = List.map #1 factors
                  fun subsets [] = [oneI]
                    | subsets (p :: rest) =
                        let val sub = subsets rest
                        in sub @ List.map (fn s => IntInf.* (p, s)) sub end
                  val pos = subsets ps
                in
                  pos @ List.map IntInf.~ pos
                end

              val discBad =
                let
                  val {factors, ...} = FactorInt.factorInt (IntInf.abs (IntInf.* (twoI, IntInf.* (bigB, bigB'))))
                in
                  List.map #1 factors
                end

              fun locallySoluble (aC : IntInf.int, bC : IntInf.int, d : IntInf.int) : bool =
                let
                  val c = IntInf.quot (bC, d)
                  (* Real solubility: d*z^4 + aC*z^2*t^2 + c*t^4 >= 0 somewhere on R^2 \ {0} *)
                  val realOk =
                    if IntInf.> (d, zeroI) orelse IntInf.> (c, zeroI) then true
                    else
                      let val discQ = IntInf.- (IntInf.* (aC, aC), IntInf.* (fourI, IntInf.* (d, c)))
                      in IntInf.>= (discQ, zeroI) andalso IntInf.> (aC, zeroI) end
                  fun localP p =
                    if IntInf.> (p, IntInf.fromInt 1009) then true
                    else
                    let
                      val pad = if p = twoI then 3 else 1
                      val pInt = IntInf.toInt p
                      fun vpVal (n : IntInf.int) : int * IntInf.int =
                        if n = zeroI then (1000000000, zeroI)
                        else
                          case MathBits.valuation (IntInf.abs n, p) of
                            SOME pair => pair
                          | NONE => (0, IntInf.abs n)
                      fun isPadicSq n =
                        if n = zeroI then true
                        else
                          let
                            val (v, oddR) = vpVal n
                            val sOdd = if IntInf.< (n, zeroI) then IntInf.~ oddR else oddR
                          in
                            v mod 2 = 0 andalso
                            (if p = twoI then modPos (sOdd, eightI) = oneI
                             else ArithFn.kronecker (sOdd, p) = 1)
                          end
                      (* Exact Hensel-pruned p-adic solubility for y^2 = c4*x^4 + c2*x^2 + c0 *)
                      fun checkPoly (c4 : IntInf.int, c2 : IntInf.int, c0 : IntInf.int, initXs : IntInf.int list) : bool =
                        let
                          fun recX (x : IntInf.int, m : int, pm : IntInf.int) : bool =
                            if m > 30 then true
                            else
                              let
                                val x2 = IntInf.* (x, x)
                                val fx = IntInf.+ (IntInf.* (c4, IntInf.* (x2, x2)),
                                           IntInf.+ (IntInf.* (c2, x2), c0))
                              in
                                if isPadicSq fx then true
                                else
                                  let
                                    val (vf, _) = vpVal fx
                                    val dfx = IntInf.+ (IntInf.* (fourI, IntInf.* (c4, IntInf.* (x2, x))),
                                                IntInf.* (twoI, IntInf.* (c2, x)))
                                    val (vdf, _) = vpVal dfx
                                  in
                                    if vf > 2 * vdf then true
                                    else
                                      let
                                        val deltaMin = Int.min (m + vdf, 2 * m)
                                      in
                                        if deltaMin >= vf + pad then false
                                        else
                                          let
                                            val pmNext = IntInf.* (pm, p)
                                            fun tryDigit k =
                                              if k >= pInt then false
                                              else if recX (IntInf.+ (x, IntInf.* (IntInf.fromInt k, pm)), m + 1, pmNext)
                                              then true
                                              else tryDigit (k + 1)
                                          in
                                            tryDigit 0
                                          end
                                      end
                                  end
                              end
                        in
                          List.exists (fn x0 => recX (x0, 1, p)) initXs
                        end
                    in
                      isPadicSq d orelse isPadicSq c orelse
                      checkPoly (d, aC, c, List.tabulate (pInt, IntInf.fromInt)) orelse
                      checkPoly (c, aC, d, [zeroI])
                    end
                in
                  realOk andalso List.all localP discBad
                end

              fun countAndFind (aC, bC, isDual) =
                let
                  val divs = squarefreeDivs bC
                  val sel = List.filter (fn d => locallySoluble (aC, bC, d)) divs
                  val found = ref ([] : Rational.t point list)
                  val () = List.app (fn d =>
                    let
                      val c = IntInf.quot (bC, d)
                      fun tryT (t, lim) =
                        if t > lim then ()
                        else
                          let
                            val ti = IntInf.fromInt t
                            val t2 = IntInf.* (ti, ti)
                            fun tryZ z =
                              if z > lim then tryT (t + 1, lim)
                              else
                                let
                                  val zi = IntInf.fromInt z
                                in
                                  if FactorInt.gcd (IntInf.abs zi, ti) = oneI then
                                    let
                                      val z2 = IntInf.* (zi, zi)
                                      val rhs = IntInf.+ (IntInf.* (d, IntInf.* (z2, z2)),
                                        IntInf.+ (IntInf.* (aC, IntInf.* (z2, t2)), IntInf.* (c, IntInf.* (t2, t2))))
                                    in
                                      if IntInf.>= (rhs, zeroI) then
                                        case MathBits.isSquare rhs of
                                          SOME w =>
                                            let
                                              val xOn = Rational.make (IntInf.* (d, z2), t2)
                                              val yOn = Rational.make (IntInf.* (d, IntInf.* (zi, w)), IntInf.* (t2, ti))
                                              val pt =
                                                if not isDual then Affine (xOn, yOn)
                                                else
                                                  (* Dual 2-isogeny phi': E' -> E: (X, Y) -> (Y^2/(4 X^2), Y*(X^2 - B')/(8 X^2)) *)
                                                  if Rational.isZero xOn then Inf
                                                  else
                                                    let
                                                      val xr = Rational./ (Rational.* (yOn, yOn), Rational.* (Rational.fromInt 4, Rational.* (xOn, xOn)))
                                                      val yr = Rational./ (Rational.* (yOn, Rational.- (Rational.* (xOn, xOn), Rational.fromIntInf bigB')),
                                                        Rational.* (Rational.fromInt 8, Rational.* (xOn, xOn)))
                                                    in
                                                      Affine (xr, yr)
                                                    end
                                              val ptMin = changePointInvCtx ratCtx (pt, chInt)
                                            in
                                              if ptMin <> Inf andalso isOnCurveCtx ratCtx (#model eMin, ptMin)
                                              then found := ptMin :: !found else ();
                                              tryZ (z + 1)
                                            end
                                        | NONE => tryZ (z + 1)
                                      else tryZ (z + 1)
                                    end
                                  else tryZ (z + 1)
                                end
                          in
                            tryZ 1
                          end
                    in
                      tryT (1, 45)
                    end) sel
                in
                  (List.length sel, !found)
                end

              val (sz1, pts1) = countAndFind (bigA, bigB, false)
              val (sz2, pts2) = countAndFind (bigA', bigB', true)
              fun log2Int k = if k <= 1 then 0 else 1 + log2Int (k div 2)
              val ub = Int.max (0, log2Int sz1 + log2Int sz2 - 2)
            in
              (ub, pts1 @ pts2)
            end
        | [] =>
            (* E(Q)[2] = 0: genuine 2-Selmer group Sel^(2)(E/Q) inside K(S,2)_{N=1} via local Kummer subspaces *)
            let
              val _ = wInt
              val b2R = #b2 eMin and b4R = #b4 eMin and b6R = #b6 eMin
              val u2 = Rational.num b2R
              val u1 = Rational.num (Rational.* (Rational.fromInt 8, b4R))
              val u0 = Rational.num (Rational.* (Rational.fromInt 16, b6R))
              val fCubicRaw = IntPoly.fromCoeffs (Vector.fromList [u0, u1, u2, oneI])
              val (fCubic, chPoly) = Nf.polRedAbs fCubicRaw
              val bnfK = Bnf.init {poly = fCubic, prec = 64, tech = NONE}
              val nfK = Bnf.nf bnfK
              fun evalIntPolyK (poly : IntPoly.t, xK : Nf.elt) : Nf.elt =
                let
                  val deg = IntPoly.degree poly
                  fun loop (k, acc) =
                    if k < 0 then acc
                    else
                      let
                        val c = IntPoly.coeff (poly, k)
                        val cK = Nf.fromCoords (Vector.fromList [Rational.fromIntInf c, Rational.zero, Rational.zero])
                      in
                        loop (k - 1, Nf.eltAdd (nfK, Nf.eltMul (nfK, acc, xK), cK))
                      end
                in
                  loop (deg, Nf.zero nfK)
                end
              fun fromRatK (q : Rational.t) : Nf.elt =
                Nf.fromCoords (Vector.fromList [q, Rational.zero, Rational.zero])
              val theta =
                let val cand = Nf.algToBasis (nfK, chPoly) in
                  if evalIntPolyK (fCubicRaw, cand) = Nf.zero nfK then cand
                  else
                    (* Fallback: solve roots of fCubicRaw in nfK via Bnf over fCubicRaw *)
                    Nf.algToBasis (nfK, RatPoly.x)
                end
              val (bnfUse, nfUse, thetaUse) =
                if evalIntPolyK (fCubicRaw, theta) = Nf.zero nfK then (bnfK, nfK, theta)
                else
                  let
                    val bRaw = Bnf.init {poly = fCubicRaw, prec = 64, tech = NONE}
                    val nRaw = Bnf.nf bRaw
                  in
                    (bRaw, nRaw, Nf.algToBasis (nRaw, RatPoly.x))
                  end

              (* F_2 linear algebra helpers over bool vector *)
              fun xorVec (a : bool vector, b : bool vector) : bool vector =
                Vector.tabulate (Vector.length a, fn i => Vector.sub (a, i) <> Vector.sub (b, i))
              fun firstOne (v : bool vector) : int option =
                let
                  val n = Vector.length v
                  fun go i = if i >= n then NONE else if Vector.sub (v, i) then SOME i else go (i + 1)
                in
                  go 0
                end
              (* Echelonize a list of vectors (basis of span); returns list of (pivIdx, vec) *)
              fun f2Echelon (vecs : bool vector list) : (int * bool vector) list =
                let
                  fun reduce (v, []) = (v, firstOne v)
                    | reduce (v, (piv, bVec) :: rest) =
                        if Vector.sub (v, piv) then reduce (xorVec (v, bVec), rest)
                        else reduce (v, rest)
                  fun insert (v, ech) =
                    case reduce (v, ech) of
                      (_, NONE) => ech
                    | (vr, SOME piv) => (piv, vr) :: ech
                in
                  List.foldl insert [] vecs
                end
              fun f2ReduceMod (ech : (int * bool vector) list, v : bool vector) : bool vector =
                case ech of
                  [] => v
                | (piv, bVec) :: rest =>
                    if Vector.sub (v, piv) then f2ReduceMod (rest, xorVec (v, bVec))
                    else f2ReduceMod (rest, v)

              (* Compute kernel of columns phiCols : bool vector list (each vector is phi(b_i) in F_2^L),
                 returning basis vectors as combinations of [b_0, ..., b_{d-1}] in F_2^d *)
              fun f2PreimageKernel (phiCols : bool vector list, targetSpan : bool vector list) : bool vector list =
                let
                  val d = List.length phiCols
                  val echT = f2Echelon targetSpan
                  val rems = List.map (fn c => f2ReduceMod (echT, c)) phiCols
                  val nRows = case rems of [] => 0 | r :: _ => Vector.length r
                  (* Augment each column index i in 0..d-1 with identity vector e_i *)
                  val augPairs = List.tabulate (d, fn i =>
                    (List.nth (rems, i), Vector.tabulate (d, fn j => j = i)))
                  fun step ([], pivs, ker) = List.rev ker
                    | step ((rVec, kVec) :: rest, pivs, ker) =
                        let
                          fun red (r, k, []) = (r, k, firstOne r)
                            | red (r, k, (p, pr, pk) :: ps) =
                                if Vector.sub (r, p) then red (xorVec (r, pr), xorVec (k, pk), ps)
                                else red (r, k, ps)
                        in
                          case red (rVec, kVec, pivs) of
                            (_, kFin, NONE) => step (rest, pivs, kFin :: ker)
                          | (rFin, kFin, SOME p) => step (rest, (p, rFin, kFin) :: pivs, ker)
                        end
                in
                  if nRows = 0 then
                    List.tabulate (d, fn i => Vector.tabulate (d, fn j => j = i))
                  else
                    step (augPairs, [], [])
                end

              fun combineK (elts : Nf.elt list, mask : bool vector) : Nf.elt =
                let
                  fun go ([], _, acc) = acc
                    | go (x :: xs, i, acc) =
                        if Vector.sub (mask, i) then go (xs, i + 1, Nf.eltMul (nfUse, acc, x))
                        else go (xs, i + 1, acc)
                in
                  go (elts, 0, Nf.one nfUse)
                end

              (* Build K(S, 2) generators *)
              val discInt = IntInf.abs (Rational.num (#disc eMin))
              val sPrimes =
                let
                  val {factors, ...} = FactorInt.factorInt (IntInf.* (twoI, if discInt = zeroI then oneI else discInt))
                in
                  List.map #1 factors
                end
              val sIdeals = List.concat (List.map (fn p => Ideal.primeDec (nfUse, p, NONE)) sPrimes)
              val (wTu, tuElt) = Bnf.torsionUnit bnfUse
              val unitGens =
                (if wTu mod 2 = 0 then [tuElt] else []) @ Bnf.fundUnits bnfUse
              val {group = clGrp, gens = clGens} = Bnf.classGroup bnfUse
              val clCycs = AbelianGroup.invariants clGrp
              val cl2Gens =
                ListPair.foldr (fn (dC, gIdl, acc) =>
                  if IntInf.rem (dC, twoI) = zeroI then
                    let
                      val jIdl = Ideal.pow (nfUse, gIdl, IntInf.quot (dC, twoI))
                      val j2 = Ideal.pow (nfUse, jIdl, twoI)
                    in
                      case #generator (Bnf.isPrincipal (bnfUse, j2)) of
                        SOME beta => beta :: acc
                      | NONE => acc
                    end
                  else acc) [] (clCycs, clGens)
              val evenClIdx =
                let
                  fun collect ([], _, acc) = List.rev acc
                    | collect (dC :: ds, j, acc) =
                        collect (ds, j + 1, if IntInf.rem (dC, twoI) = zeroI then j :: acc else acc)
                in
                  collect (clCycs, 0, [])
                end
              val sGens =
                if List.null sIdeals then []
                else if List.null evenClIdx then
                  List.mapPartial (fn pr =>
                    let
                      val idl = Ideal.fromPrime (nfUse, pr)
                      val {classCoords, ...} = Bnf.isPrincipal (bnfUse, idl)
                      val adj = ListPair.foldl (fn (cJ, (dJ, gJ), aIdl) =>
                        let
                          val inv2 = IntInf.quot (IntInf.+ (dJ, oneI), twoI)
                          val aJ = modPos (IntInf.* (cJ, inv2), dJ)
                        in
                          if aJ = zeroI then aIdl
                          else Ideal.mul (nfUse, aIdl, Ideal.pow (nfUse, gJ, IntInf.* (twoI, IntInf.- (dJ, aJ))))
                        end) idl (classCoords, ListPair.zip (clCycs, clGens))
                    in
                      #generator (Bnf.isPrincipal (bnfUse, adj))
                    end) sIdeals
                else
                  let
                    val pCols = List.map (fn pr =>
                      let val cc = #classCoords (Bnf.isPrincipal (bnfUse, Ideal.fromPrime (nfUse, pr)))
                      in Vector.fromList (List.map (fn j => IntInf.rem (List.nth (cc, j), twoI) <> zeroI) evenClIdx) end) sIdeals
                    val kMasks = f2PreimageKernel (pCols, [])
                  in
                    List.mapPartial (fn mask =>
                      let
                        val idl =
                          let
                            fun go ([], _, a) = a
                              | go (pr :: prs, i, a) =
                                  if Vector.sub (mask, i) then go (prs, i + 1, Ideal.mul (nfUse, a, Ideal.fromPrime (nfUse, pr)))
                                  else go (prs, i + 1, a)
                          in
                            go (sIdeals, 0, Ideal.fromInt (nfUse, oneI))
                          end
                        val {classCoords, ...} = Bnf.isPrincipal (bnfUse, idl)
                        val adj = ListPair.foldl (fn (cJ, (dJ, gJ), aIdl) =>
                          let
                            val aJ =
                              if IntInf.rem (dJ, twoI) = zeroI then IntInf.quot (modPos (cJ, dJ), twoI)
                              else modPos (IntInf.* (cJ, IntInf.quot (IntInf.+ (dJ, oneI), twoI)), dJ)
                          in
                            if aJ = zeroI then aIdl
                            else Ideal.mul (nfUse, aIdl, Ideal.pow (nfUse, gJ, IntInf.* (twoI, IntInf.- (dJ, aJ))))
                          end) idl (classCoords, ListPair.zip (clCycs, clGens))
                      in
                        #generator (Bnf.isPrincipal (bnfUse, adj))
                      end) kMasks
                  end
              val ks2Raw = unitGens @ cl2Gens @ sGens

              (* Filter by N_{K/Q}(delta) in Q_x^2 *)
              val ks2Norm1 =
                if List.null ks2Raw then []
                else
                  let
                    val norms = List.map (fn g => Nf.eltNorm (nfUse, g)) ks2Raw
                    val normPrimes =
                      let
                        fun addPs (n, ps) =
                          let val {factors, ...} = FactorInt.factorInt (IntInf.abs n)
                              fun ins ((p, _), l) = if List.exists (fn q => q = p) l then l else p :: l
                          in List.foldl ins ps factors end
                        val p0 = List.foldl (fn (q, acc) => addPs (Rational.den q, addPs (Rational.num q, acc))) sPrimes norms
                      in
                        p0
                      end
                    fun normVec q =
                      let
                        val sgnBit = Rational.< (q, Rational.zero)
                        val pBits = List.map (fn p =>
                          let
                            val vn = case MathBits.valuation (IntInf.abs (Rational.num q), p) of SOME (v, _) => v | NONE => 0
                            val vd = case MathBits.valuation (Rational.den q, p) of SOME (v, _) => v | NONE => 0
                          in
                            (vn + vd) mod 2 <> 0
                          end) normPrimes
                      in
                        Vector.fromList (sgnBit :: pBits)
                      end
                    val nCols = List.map normVec norms
                    val kMasks = f2PreimageKernel (nCols, [])
                  in
                    List.map (fn m => combineK (ks2Raw, m)) kMasks
                  end

              (* Filter by real place v = infinity *)
              val (rSig, _) = Nf.sign nfUse
              val selInf =
                if List.null ks2Norm1 then []
                else if rSig = 1 then
                  let
                    val cols = List.map (fn g =>
                      let val sv = Nf.eltSign (nfUse, g)
                      in Vector.fromList [Vector.sub (sv, 0) < 0] end) ks2Norm1
                    val masks = f2PreimageKernel (cols, [])
                  in
                    List.map (fn m => combineK (ks2Norm1, m)) masks
                  end
                else
                  let
                    val thEmb = Nf.eltEmbed 64 (nfUse, thetaUse)
                    val thVals = List.tabulate (3, fn i =>
                      BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid (ComplexBall.re (Vector.sub (thEmb, i)))))
                    val orderIdx =
                      let
                        val pairs = List.tabulate (3, fn i => (i, List.nth (thVals, i)))
                        fun ins x [] = [x]
                          | ins (i, v) ((j, w) :: rs) = if v > w then (i, v) :: (j, w) :: rs else (j, w) :: ins (i, v) rs
                      in
                        List.map #1 (List.foldl (fn (x, a) => ins x a) [] pairs)
                      end
                    val targetInf = [Vector.fromList [
                      List.nth (orderIdx, 0) = List.nth (orderIdx, 0) andalso true,
                      List.nth (orderIdx, 1) = List.nth (orderIdx, 1) andalso true,
                      false
                    ]]
                    fun embSignVec g =
                      let val sv = Nf.eltSign (nfUse, g) in
                        Vector.fromList (List.map (fn idx => Vector.sub (sv, idx) < 0) orderIdx)
                      end
                    val cols = List.map embSignVec ks2Norm1
                    val masks = f2PreimageKernel (cols,
                      [Vector.fromList [true, true, false]])
                    val _ = targetInf
                  in
                    List.map (fn m => combineK (ks2Norm1, m)) masks
                  end

              (* Finite local places p | 2 * disc(E_min) *)
              fun evalCubicAtRat (u : Rational.t) : Rational.t =
                let
                  val u2R = Rational.* (u, u)
                  val u3R = Rational.* (u2R, u)
                in
                  Rational.+ (u3R, Rational.+ (Rational.* (b2R, u2R),
                    Rational.+ (Rational.* (Rational.fromInt 8, Rational.* (b4R, u)),
                                Rational.* (Rational.fromInt 16, b6R))))
                end
              fun evalCubicDeriv (u : IntInf.int) : IntInf.int =
                IntInf.+ (IntInf.* (threeI, IntInf.* (u, u)),
                  IntInf.+ (IntInf.* (twoI, IntInf.* (u2, u)), u1))
              fun isRatPadicSq (q : Rational.t, p : IntInf.int) : bool =
                if Rational.isZero q then false
                else
                  let
                    val n = Rational.num q and d = Rational.den q
                    val (vn, on) = case MathBits.valuation (IntInf.abs n, p) of SOME pair => pair | NONE => (0, IntInf.abs n)
                    val (vd, od) = case MathBits.valuation (d, p) of SOME pair => pair | NONE => (0, d)
                    val sgn = if Rational.< (q, Rational.zero) then IntInf.~ oneI else oneI
                    val odd = IntInf.* (sgn, IntInf.* (on, od))
                  in
                    (vn - vd) mod 2 = 0 andalso
                    (if p = twoI then modPos (odd, IntInf.fromInt 8) = oneI
                     else ArithFn.kronecker (odd, p) = 1)
                  end

              fun findQpRoots (p : IntInf.int) : IntInf.int list =
                let
                  val pModLim = IntInf.toInt (IntInf.min (p, IntInf.fromInt 500))
                  fun liftNewton (u0, modP, steps) =
                    if steps <= 0 then modPos (u0, modP)
                    else
                      let
                        val fv = IntInf.+ (IntInf.* (u0, IntInf.* (u0, u0)),
                          IntInf.+ (IntInf.* (u2, IntInf.* (u0, u0)), IntInf.+ (IntInf.* (u1, u0), u0)))
                        val _ = fv
                        val g0 = Rational.num (evalCubicAtRat (Rational.fromIntInf u0))
                        val dg = evalCubicDeriv u0
                      in
                        case MathBits.valuation (IntInf.abs dg, p) of
                          SOME (vd, _) =>
                            if vd > 8 then u0
                            else
                              let
                                val pPowD = powInf (p, vd)
                                val dgUnit = IntInf.quot (dg, pPowD)
                                val nextMod = IntInf.* (modP, modP)
                                val invDg = invModP ("selmerLift", dgUnit, nextMod)
                                val gDiv = IntInf.quot (g0, pPowD)
                                val uNext = modPos (IntInf.- (u0, IntInf.* (gDiv, invDg)), nextMod)
                              in
                                liftNewton (uNext, nextMod, steps - 1)
                              end
                        | NONE =>
                            let
                              val nextMod = IntInf.* (modP, modP)
                              val invDg = invModP ("selmerLift", dg, nextMod)
                              val uNext = modPos (IntInf.- (u0, IntInf.* (g0, invDg)), nextMod)
                            in
                              liftNewton (uNext, nextMod, steps - 1)
                            end
                      end
                  fun search (uBase, pPow, depth, acc) =
                    if depth > 8 then acc
                    else
                      let
                        val gBase = Rational.num (evalCubicAtRat (Rational.fromIntInf uBase))
                        val dg = evalCubicDeriv uBase
                        val vg = case MathBits.valuation (IntInf.abs gBase, p) of SOME (v, _) => v | NONE => 100
                        val vd = case MathBits.valuation (IntInf.abs dg, p) of SOME (v, _) => v | NONE => 100
                      in
                        if vg > 2 * vd andalso vg >= depth then
                          let val r = liftNewton (uBase, IntInf.* (pPow, p), 4)
                          in r :: acc end
                        else
                          let
                            val pNext = IntInf.* (pPow, p)
                            fun loopK (k, a) =
                              if k >= pModLim then a
                              else
                                let
                                  val uk = IntInf.+ (uBase, IntInf.* (IntInf.fromInt k, pPow))
                                  val gk = Rational.num (evalCubicAtRat (Rational.fromIntInf uk))
                                in
                                  if IntInf.rem (gk, pNext) = zeroI then
                                    search (uk, pNext, depth + 1, a)
                                  else loopK (k + 1, a)
                                end
                          in
                            loopK (0, acc)
                          end
                      end
                  val rawRoots =
                    if IntInf.> (p, IntInf.fromInt 13) then
                      let
                        val ff = FiniteField.init (p, 1)
                        val fctx = FiniteField.finiteFieldCtx ff
                        val rCtx = #ring (#field fctx)
                        val poly = PolyCtx.normalize rCtx (Vector.fromList
                          [FiniteField.ofInt (ff, modPos (u0, p)),
                           FiniteField.ofInt (ff, modPos (u1, p)),
                           FiniteField.ofInt (ff, modPos (u2, p)),
                           FiniteField.one ff])
                        val (_, facs) = PolyCtx.factorFiniteField fctx poly
                        fun getRoot fac =
                          let
                            val c = Vector.sub (fac, 0)
                            val cs = FiniteField.toCoeffs (ff, FiniteField.neg (ff, c))
                          in
                            if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
                          end
                        val rModP = List.mapPartial (fn (fac, _) =>
                          if PolyCtx.degree fac = 1 then SOME (getRoot fac) else NONE) facs
                      in
                        List.foldl (fn (r0, acc) =>
                          let
                            val dg = evalCubicDeriv r0
                          in
                            if IntInf.rem (dg, p) <> zeroI then liftNewton (r0, p, 4) :: acc
                            else search (r0, p, 1, acc)
                          end) [] rModP
                      end
                    else
                      search (zeroI, oneI, 0, [])
                  val pChk = powInf (p, 12)
                  fun dedup ([], a) = List.rev a
                    | dedup (r :: rs, a) =
                        if List.exists (fn q => IntInf.rem (IntInf.- (r, q), pChk) = zeroI) a
                        then dedup (rs, a) else dedup (rs, r :: a)
                in
                  dedup (rawRoots, [])
                end

              fun filterAtPrime (p : IntInf.int, curBasis : Nf.elt list) : Nf.elt list =
                if List.null curBasis then []
                else
                  let
                    val prs = Ideal.primeDec (nfUse, p, NONE)
                    val unifList = List.map (fn pI =>
                      let
                        val g = if Nf.eltVal (nfUse, #gen pI, pI) = SOME 1 then #gen pI
                                else Nf.eltAdd (nfUse, #gen pI, Nf.fromCoords (Vector.fromList [Rational.fromIntInf p, Rational.zero, Rational.zero]))
                      in
                        Ideal.chinese (nfUse, List.map (fn qI =>
                          if qI = pI then (qI, 2, g) else (qI, 1, Nf.one nfUse)) prs, NONE)
                      end) prs
                    val modlIdl =
                      if p = twoI then
                        List.foldl (fn (qI, a) =>
                          Ideal.mul (nfUse, a, Ideal.pow (nfUse, Ideal.fromPrime (nfUse, qI), IntInf.fromInt (2 * #e qI + 1))))
                          (Ideal.fromInt (nfUse, oneI)) prs
                      else
                        List.foldl (fn (qI, a) => Ideal.mul (nfUse, a, Ideal.fromPrime (nfUse, qI))) (Ideal.fromInt (nfUse, oneI)) prs
                    val bidP = Ideal.star (nfUse, (modlIdl, Vector.tabulate (rSig, fn _ => false)))
                    val cycP = AbelianGroup.invariants (Ideal.bidGroup bidP)
                    val evenBidIdx =
                      let fun go ([], _, a) = List.rev a
                            | go (dC :: ds, j, a) = go (ds, j + 1, if IntInf.rem (dC, twoI) = zeroI then j :: a else a)
                      in go (cycP, 0, []) end
                    fun mapElt (alpha : Nf.elt) : bool vector =
                      let
                        val vs = List.map (fn pI => case Nf.eltVal (nfUse, alpha, pI) of SOME v => v | NONE => 0) prs
                        val unitAdj = ListPair.foldl (fn (v, piE, a) =>
                          if v = 0 then a else Nf.eltMul (nfUse, a, Nf.eltPow (nfUse, piE, IntInf.fromInt (~v))))
                          alpha (vs, unifList)
                        val cs = Nf.toCoords unitAdj
                        val den = Vector.foldl (fn (q, a) =>
                          IntInf.quot (IntInf.* (a, Rational.den q), FactorInt.gcd (a, Rational.den q))) oneI cs
                        val den2 = fromRatK (Rational.fromIntInf (IntInf.* (den, den)))
                        val intUnit = Nf.eltMul (nfUse, unitAdj, den2)
                        val lg = Ideal.log (nfUse, intUnit, bidP)
                        val vBits = List.map (fn v => v mod 2 <> 0) vs
                        val lBits = List.map (fn j => IntInf.rem (List.nth (lg, j), twoI) <> zeroI) evenBidIdx
                      in
                        Vector.fromList (vBits @ lBits)
                      end
                    val rootsQp = findQpRoots p
                    val dimE2 = if List.length rootsQp = 3 then 2 else List.length rootsQp
                    val dimLocal = (if p = twoI then 1 else 0) + dimE2
                    val imVecs = ref ([] : bool vector list)
                    val imEch = ref ([] : (int * bool vector) list)
                    fun addSampleVec v =
                      let
                        val vr = f2ReduceMod (!imEch, v)
                      in
                        case firstOne vr of
                          NONE => ()
                        | SOME piv =>
                            (imVecs := v :: !imVecs;
                             imEch := (piv, vr) :: !imEch)
                      end
                    (* 1. Image of 2-torsion points over Q_p *)
                    val () =
                      List.app (fn u0 =>
                        if List.length (!imVecs) >= dimLocal then ()
                        else
                          let
                            val u0K = fromRatK (Rational.fromIntInf u0)
                            val diffK = Nf.eltSub (nfUse, u0K, thetaUse)
                            val valList = List.map (fn pI =>
                              (pI, case Nf.eltVal (nfUse, diffK, pI) of SOME v => v | NONE => 1000)) prs
                            val (bestP, bestV) = List.foldl (fn ((pI, v), (bp, bv)) =>
                              if v > bv then (pI, v) else (bp, bv)) (List.hd valList) valList
                            val _ = bestV
                            val dgVal = fromRatK (Rational.fromIntInf (evalCubicDeriv u0))
                            val eNeed = if p = twoI then 16 else 12
                            val congs = List.map (fn (pI, _) =>
                              if pI = bestP then (pI, eNeed, dgVal) else (pI, eNeed, diffK)) valList
                            val imgT = Ideal.chinese (nfUse, congs, NONE)
                          in
                            addSampleVec (mapElt imgT)
                          end) rootsQp
                    (* 2. Sample points u in Q_p with g(u) a square in Q_p *)
                    val () =
                      let
                        val pMod = IntInf.toInt (IntInf.min (p, IntInf.fromInt 40))
                        fun tryRationalU u =
                          if List.length (!imVecs) >= dimLocal then ()
                          else
                            let val gv = evalCubicAtRat u in
                              if isRatPadicSq (gv, p) then
                                let val img = Nf.eltSub (nfUse, fromRatK u, thetaUse)
                                in addSampleVec (mapElt img) end
                              else ()
                            end
                        fun samplePow (m, maxM) =
                          if m > maxM orelse List.length (!imVecs) >= dimLocal then ()
                          else
                            let
                              val denP = powInf (p, 2 * m)
                              fun tryA a =
                                if a > 64 orelse List.length (!imVecs) >= dimLocal then ()
                                else (tryRationalU (Rational.make (IntInf.fromInt a, denP));
                                      tryRationalU (Rational.make (IntInf.fromInt (~a), denP));
                                      tryA (a + 1))
                            in
                              tryA 1;
                              samplePow (m + 1, maxM)
                            end
                      in
                        samplePow (0, if p = twoI then 3 else 2);
                        if List.length (!imVecs) < dimLocal then
                          let
                            fun trySmallU (a, b) =
                              if a > 30 orelse List.length (!imVecs) >= dimLocal then ()
                              else if b > pMod then trySmallU (a + 1, 1)
                              else
                                (tryRationalU (Rational.make (IntInf.fromInt a, IntInf.fromInt b));
                                 trySmallU (a, b + 1))
                          in
                            trySmallU (~20, 1)
                          end
                        else ()
                      end
                  in
                    if List.length (!imVecs) < dimLocal then curBasis
                    else
                      let
                        val cols = List.map mapElt curBasis
                        val masks = f2PreimageKernel (cols, !imVecs)
                      in
                        List.map (fn m => combineK (curBasis, m)) masks
                      end
                  end

              val selFinal =
                List.foldl (fn (p, cur) => filterAtPrime (p, cur)) selInf sPrimes
              val selmerRank = List.length selFinal
            in
              (selmerRank, [])
            end
      end

    fun filterIndependentCap (e : curve_q, pts : Rational.t point list, maxRankOpt : int option) : Rational.t point list =
      let
        val nonTors = List.filter (fn pt =>
          pt <> Inf andalso isOnCurveCtx ratCtx (#model e, pt) andalso
          case orderQ (e, pt) of SOME _ => false | NONE => true) pts
        fun dedup [] acc = List.rev acc
          | dedup (p :: ps) acc =
              if List.exists (fn q => q = p orelse q = negCtx ratCtx (#model e, p)) acc
              then dedup ps acc
              else dedup ps (p :: acc)
        val uniq = dedup nonTors []
        val sorted =
          let
            fun naiveH Inf = zeroI
              | naiveH (Affine (x, _)) = IntInf.max (IntInf.abs (Rational.num x), Rational.den x)
            val withH = List.map (fn p => (p, naiveH p)) uniq
            fun ins x [] = [x]
              | ins (p, hp) ((q, hq) :: rest) =
                  if IntInf.< (hp, hq) then (p, hp) :: (q, hq) :: rest else (q, hq) :: ins (p, hp) rest
          in
            List.map #1 (List.foldl (fn (x, a) => ins x a) [] withH)
          end
      in
        if List.null sorted orelse maxRankOpt = SOME 0 then []
        else
          let
            val hPrec = 48
            val wp = 80
            val (eMin, chMin) = minimalModel e
            val eC = initC wp (modelQToC (wp, #model eMin))
            val pData = periodsAndEta (wp, eC)
            val badPs =
              let val dAbs = IntInf.abs (Rational.num (#disc eMin)) in
                if dAbs <= oneI then [] else List.map #1 (#factors (FactorInt.factorInt dAbs))
              end
            fun hOf pt = heightWithP (hPrec, wp, eMin, chMin, eC, pData, badPs, pt)
            val wMod = #model e
            fun addQ (a, b) = addCtx ratCtx (wMod, a, b)
            fun negQ a = negCtx ratCtx (wMod, a)
            fun inSpan (p, span) = List.exists (fn q => q = p orelse q = negQ p) span
            fun extendSpan ([], _, span) = span
              | extendSpan (b :: _, span, acc) =
                  let
                    val b2 = addQ (b, b)
                    val b3 = addQ (b2, b)
                    val shifts = [Inf, b, negQ b, b2, negQ b2, b3, negQ b3]
                    val newPts = List.concat (List.map (fn s =>
                      List.map (fn d => addQ (s, d)) shifts) span)
                    fun uniqSpan ([], res) = res
                      | uniqSpan (x :: xs, res) =
                          if List.exists (fn y => y = x) res then uniqSpan (xs, res)
                          else uniqSpan (xs, x :: res)
                  in
                    if List.length newPts <= 250 then uniqSpan (newPts, acc) else acc
                  end
            fun reachedCap k =
              case maxRankOpt of SOME m => k >= m | NONE => false
            fun pickIndep ([], cur, _, _, _) = List.map #1 (List.rev cur)
              | pickIndep (p :: ps, cur, gram, k, span) =
                  if reachedCap k then List.map #1 (List.rev cur)
                  else if inSpan (p, span) then pickIndep (ps, cur, gram, k, span)
                  else
                    let
                      val hp = hOf p
                    in
                      if k = 0 then
                        let
                          val span' = extendSpan ([p], [Inf], [Inf, p, negQ p, addQ (p, p), negQ (addQ (p, p))])
                        in
                          pickIndep (ps, [(p, hp)], [[hp]], 1, span')
                        end
                      else
                        let
                          val rowVec = List.map (fn (ci, hi) =>
                            let val hpci = hOf (addQ (p, ci))
                            in RealBall.divide hPrec (RealBall.sub wp (hpci, RealBall.add wp (hp, hi)), RealBall.fromInt 2) end)
                            (List.rev cur)
                          val newRows =
                            ListPair.map (fn (row, bij) => row @ [bij]) (gram, rowVec) @ [rowVec @ [hp]]
                          val mat = BallLinAlg.realFromLists newRows
                          val det = BallLinAlg.realDet hPrec mat
                          val detAbs = BigFloat.toReal (BigFloat.ToNearestEven, BigFloat.abs (RealBall.mid det))
                        in
                          if not (RealBall.containsZero det) andalso detAbs > 1.0e~8 then
                            let val span' = extendSpan ([p], span, span)
                            in pickIndep (ps, (p, hp) :: cur, newRows, k + 1, span') end
                          else pickIndep (ps, cur, gram, k, span)
                        end
                    end
          in
            pickIndep (sorted, [], [], 0, [Inf])
          end
      end

    fun filterIndependent (e : curve_q, pts : Rational.t point list) : Rational.t point list =
      filterIndependentCap (e, pts, NONE)
  in
    val twoCover = twoCover
    val ratPoints = ratPoints

    fun rankInit (e : curve_q) : rank_ctx =
      let
        val (eMin, chMin) = minimalModel e
        val (eInt, _) = integralModel eMin
        val gr = globalRed eMin
        val tr = #gens (torsQ eMin)
        val (ub, twoPts) = computeSelmer2Upper (eMin, #model eInt)
      in
        {
          curve = e,
          minCurve = eMin,
          minChange = chMin,
          conductor = #conductor gr,
          torsion = tr,
          selmer2Upper = ub,
          twoIsoPts = twoPts
        }
      end

    fun saturation (e : curve_q, pts : Rational.t point list, maxPrime : int)
          : Rational.t point list * IntInf.int =
      let
        val basis = ref (filterIndependent (e, pts))
        val idxProd = ref oneI
        val r = List.length (!basis)
        val {gens = torsGens, ...} = torsQ e
        val allTors =
          let
            fun gen ([], acc) = acc
              | gen (g :: gs, acc) =
                  let
                    fun pows (b, cur, a) =
                      if cur = b then a
                      else pows (b, addCtx ratCtx (#model e, cur, g), cur :: a)
                  in
                    gen (gs, List.concat (List.map (fn b =>
                      pows (b, addCtx ratCtx (#model e, b, g), [b])) acc))
                  end
          in
            gen (torsGens, [Inf])
          end
        fun satPrime (p : int) =
          if r = 0 then ()
          else
            let
              val pInf = IntInf.fromInt p
              val w = #model e
              val qMax = IntInf.fromInt (Int.max (2500, 120 * p))
              (* Try linear combinations c_0 P_0 + ... + c_{r-1} P_{r-1} mod p filtered by good primes q *)
              fun gatherAux () =
                let
                  val curBasis = !basis
                  val allCheckPts = curBasis @ allTors
                  fun gather (q, acc) =
                    if List.length acc >= 6 orelse IntInf.> (q, qMax) then List.rev acc
                    else if q = pInf orelse
                            IntInf.rem (Rational.num (#disc e), q) = zeroI orelse
                            IntInf.rem (Rational.den (#disc e), q) = zeroI then
                      gather (Prime.nextPrime (IntInf.+ (q, oneI)), acc)
                    else
                      let
                        val denOk = List.all (fn pt =>
                          case pt of
                            Inf => true
                          | Affine (x, y) =>
                              IntInf.rem (Rational.den x, q) <> zeroI andalso
                              IntInf.rem (Rational.den y, q) <> zeroI) allCheckPts
                      in
                        if not denOk then gather (Prime.nextPrime (IntInf.+ (q, oneI)), acc)
                        else
                          let
                            val fq = FiniteField.init (q, 1)
                            val wFf = {
                              a1 = FiniteField.ofInt (fq, ratModP ("sat", #a1 w, q)),
                              a2 = FiniteField.ofInt (fq, ratModP ("sat", #a2 w, q)),
                              a3 = FiniteField.ofInt (fq, ratModP ("sat", #a3 w, q)),
                              a4 = FiniteField.ofInt (fq, ratModP ("sat", #a4 w, q)),
                              a6 = FiniteField.ofInt (fq, ratModP ("sat", #a6 w, q))
                            }
                            val eFf = initFf (fq, wFf)
                            val nq = cardFf (NONE, eFf)
                          in
                            if IntInf.rem (nq, pInf) = zeroI then
                              let
                                fun toFf Inf = Inf
                                  | toFf (Affine (x, y)) =
                                      Affine (FiniteField.ofInt (fq, ratModP ("sat", x, q)),
                                              FiniteField.ofInt (fq, ratModP ("sat", y, q)))
                                val basisFf = List.map toFf curBasis
                                val torsFf = List.map toFf allTors
                                val testOrd = IntInf.quot (nq, pInf)
                              in
                                gather (Prime.nextPrime (IntInf.+ (q, oneI)),
                                        (eFf, basisFf, torsFf, testOrd) :: acc)
                              end
                            else gather (Prime.nextPrime (IntInf.+ (q, oneI)), acc)
                          end
                      end
                in
                  gather (threeI, [])
                end
              fun isPModQ ((eFf, basisFf, torsFf, testOrd), cVec, tIdx) =
                let
                  val wFf = #model eFf
                  val ctxFf = #ctx eFf
                  val tFf = List.nth (torsFf, tIdx)
                  val ptSum = ListPair.foldl (fn (c, ptFf, acc) =>
                    if c = 0 then acc
                    else addCtx ctxFf (wFf, acc, mulCtx ctxFf (wFf, ptFf, IntInf.fromInt c)))
                    tFf (cVec, basisFf)
                in
                  mulCtx ctxFf (wFf, ptSum, testOrd) = Inf
                end
              fun repeat () =
                let
                  val auxPrimes = gatherAux ()
                  fun enumCombos (i, cur, firstNz) =
                    if i = r then
                      if not firstNz then NONE
                      else
                        let
                          val cList = List.rev cur
                          fun tryTors ([], _) = NONE
                            | tryTors (tPt :: ts, tIdx) =
                                if List.all (fn aux => isPModQ (aux, cList, tIdx)) auxPrimes
                                then
                                  let
                                    val sumPt = ListPair.foldl (fn (c, pt, acc) =>
                                      if c = 0 then acc
                                      else addCtx ratCtx (w, acc, mulCtx ratCtx (w, pt, IntInf.fromInt c)))
                                      Inf (cList, !basis)
                                    val target = addCtx ratCtx (w, sumPt, tPt)
                                  in
                                    case isDivisible (e, target, p) of
                                      SOME root => SOME (cList, root)
                                    | NONE => tryTors (ts, tIdx + 1)
                                  end
                                else tryTors (ts, tIdx + 1)
                        in
                          tryTors (allTors, 0)
                        end
                    else
                      let
                        val maxC = if not firstNz then 1 else p - 1
                        fun tryC c =
                          if c > maxC then NONE
                          else
                            case enumCombos (i + 1, c :: cur, firstNz orelse c <> 0) of
                              SOME res => SOME res
                            | NONE => tryC (c + 1)
                      in
                        tryC 0
                      end
                in
                  case enumCombos (0, [], false) of
                    NONE => ()
                  | SOME (cList, newPt) =>
                      let
                        fun findIdx ([], _) = 0
                          | findIdx (c :: cs, j) = if c = 1 then j else findIdx (cs, j + 1)
                        val repIdx = findIdx (cList, 0)
                        val arr = Array.fromList (!basis)
                        val () = Array.update (arr, repIdx, newPt)
                      in
                        basis := Array.foldr op:: [] arr;
                        idxProd := IntInf.* (!idxProd, pInf);
                        repeat ()
                      end
                end
            in
              repeat ()
            end
        fun loopPrimes p =
          if p > maxPrime then ()
          else
            (if Prime.isPrime (IntInf.fromInt p) then satPrime p else ();
             loopPrimes (p + 1))
        val () = loopPrimes 2
      in
        (!basis, !idxProd)
      end

    fun rank (ctx : rank_ctx, effort : int, knownPts : Rational.t point list) : rank_result =
      let
        val e = #curve ctx
        val eMin = #minCurve ctx
        val chMin = #minChange ctx
        val hBound =
          if effort <= 0 then IntInf.fromInt 12
          else if effort = 1 then IntInf.fromInt 50
          else IntInf.fromInt (Int.min (500, 50 * effort))
        val ptsSearch = ratPoints (eMin, hBound)
        val knownMin = List.map (fn p => changePointCtx ratCtx (p, chMin)) knownPts
        val allPts = ref (knownMin @ #twoIsoPts ctx @ ptsSearch)
        val ub = #selmer2Upper ctx
        val indep = ref (filterIndependentCap (eMin, !allPts, SOME ub))
        val lb0 = List.length (!indep)
        val () =
          if lb0 < ub andalso rootNo (eMin, NONE) = ~1 andalso (ub - lb0) mod 2 = 1 then
            (let val hPt = heegner 96 eMin
             in
               allPts := hPt :: !allPts;
               indep := filterIndependentCap (eMin, !allPts, SOME ub)
             end handle MathError.Error _ => ())
          else ()
        val (satPts, _) = saturation (eMin, !indep, 5)
        val finalMins = filterIndependent (eMin, satPts)
        val finalPts = List.map (fn p => changePointInvCtx ratCtx (p, chMin)) finalMins
        val lb = List.length finalPts
        val ubFinal = Int.max (lb, ub)
        val proved = (lb = ubFinal)
        val sha2 = ubFinal - lb
      in
        {lower = lb, upper = ubFinal, sha2Rank = sha2, generators = finalPts, proven = proved}
      end

    fun generators (ellHookOpt : ell_hook option, e : curve_q) : Rational.t point list * RealBall.t =
      let
        val (eMin, chMin) = minimalModel e
        val gr = globalRed eMin
        val cond = #conductor gr
        val dbHit =
          case ellHookOpt of
            NONE => NONE
          | SOME hook =>
              (let
                 val condInt = IntInf.toInt cond
               in
                 case hook condInt of
                   NONE => NONE
                 | SOME entries =>
                     let
                       fun matchModel (ent : ell_entry_raw) =
                         case #model ent of
                           [a1, a2, a3, a4, a6] =>
                             {a1 = a1, a2 = a2, a3 = a3, a4 = a4, a6 = a6} = #model eMin
                         | _ => false
                     in
                       case List.find matchModel entries of
                         SOME ent => SOME (List.map Affine (#generators ent))
                       | NONE => NONE
                     end
               end
               handle Overflow => NONE
                    | MathError.Error _ => NONE)
        val gens =
          case dbHit of
            SOME gMins => List.map (fn pt => changePointInvCtx ratCtx (pt, chMin)) gMins
          | NONE =>
              let
                val rCtx = rankInit e
                val {generators = gs, ...} = rank (rCtx, 2, [])
              in
                gs
              end
        val reg =
          if List.null gens then RealBall.one
          else BallLinAlg.realDet 96 (heightMatrix 96 (e, gens))
      in
        (gens, reg)
      end
  end

  (* ---- Section 10: p-adic Elliptic Curves, Frobenius, Log, Height, Regulator ---- *)

  local
    fun pZero (f : Padic.field, pr : int) : Padic.t = Padic.zero (f, pr)
    fun pOne (f : Padic.field, pr : int) : Padic.t = Padic.fromInt (f, oneI, pr)
    fun pFromInt (f : Padic.field, pr : int, n : int) : Padic.t = Padic.fromInt (f, IntInf.fromInt n, pr)
    fun pFromInf (f : Padic.field, pr : int, n : IntInf.int) : Padic.t = Padic.fromInt (f, n, pr)
    fun pFromRat (f : Padic.field, pr : int, q : Rational.t) : Padic.t = Padic.fromRat (f, q, pr)

    fun padicPolyNorm (coeffs : Padic.t list) : Padic.t list =
      let
        fun strip [] = []
          | strip (x :: xs) = if Padic.isZero x then strip xs else x :: xs
      in
        List.rev (strip (List.rev coeffs))
      end

    fun padicPolyDeg p = List.length p - 1

    fun padicPolyLead p =
      case List.rev p of x :: _ => x | [] => MathError.raiseError (MathError.Domain, "padicPolyLead", "zero poly")

    fun padicPolyAdd (f, a, b) =
      let
        fun go ([], ys) = ys
          | go (xs, []) = xs
          | go (x :: xs, y :: ys) = Padic.add (f, x, y) :: go (xs, ys)
      in
        padicPolyNorm (go (a, b))
      end

    fun padicPolySub (f, a, b) =
      padicPolyAdd (f, a, List.map (fn y => Padic.neg (f, y)) b)

    fun padicPolyScale (f, c, a) =
      if Padic.isZero c then [] else padicPolyNorm (List.map (fn x => Padic.mul (f, c, x)) a)

    fun padicPolyMul (f, pr, a, b) =
      if List.null a orelse List.null b then []
      else
        let
          val da = List.length a and db = List.length b
          val arr = Array.array (da + db - 1, pZero (f, pr))
          val av = Vector.fromList a and bv = Vector.fromList b
          val () =
            Vector.appi (fn (i, x) =>
              Vector.appi (fn (j, y) =>
                let val k = i + j
                in Array.update (arr, k, Padic.add (f, Array.sub (arr, k), Padic.mul (f, x, y))) end) bv) av
        in
          padicPolyNorm (Array.foldr op:: [] arr)
        end

    fun padicPolyDivRem (f, pr, a, b) =
      if List.null b then MathError.raiseError (MathError.DivByZero, "padicPolyDivRem", "zero divisor")
      else
        let
          val db = padicPolyDeg b
          val lb = padicPolyLead b
          fun shiftSub (rem, c, sh) =
            let
              val shB = List.tabulate (sh, fn _ => pZero (f, pr)) @ padicPolyScale (f, c, b)
            in
              padicPolySub (f, rem, shB)
            end
          fun go (rem, qRev) =
            let val dr = padicPolyDeg rem in
              if dr < db then (padicPolyNorm qRev, rem)
              else
                let
                  val sh = dr - db
                  val c = Padic.divF (f, padicPolyLead rem, lb)
                  val rem' = shiftSub (rem, c, sh)
                  val term = List.tabulate (sh, fn _ => pZero (f, pr)) @ [c]
                in
                  go (rem', padicPolyAdd (f, qRev, term))
                end
            end
        in
          go (padicPolyNorm a, [])
        end

    fun padicPolyDeriv (f, pr, a) =
      case a of
        [] => []
      | _ :: xs =>
          let
            fun go ([], _) = []
              | go (c :: cs, i) = Padic.mul (f, pFromInt (f, pr, i), c) :: go (cs, i + 1)
          in
            padicPolyNorm (go (xs, 1))
          end

    fun padicPolyGcdExt (f, pr, a, b) =
      let
        fun go (r0, r1, s0, s1, t0, t1) =
          if List.null r1 then (r0, s0, t0)
          else
            let
              val (q, r2) = padicPolyDivRem (f, pr, r0, r1)
              val s2 = padicPolySub (f, s0, padicPolyMul (f, pr, q, s1))
              val t2 = padicPolySub (f, t0, padicPolyMul (f, pr, q, t1))
            in
              go (r1, r2, s1, s2, t1, t2)
            end
      in
        go (a, b, [pOne (f, pr)], [], [], [pOne (f, pr)])
      end

    fun shiftPadic (f, pr, n, p) =
      if List.null p orelse n <= 0 then p
      else List.tabulate (n, fn _ => pZero (f, pr)) @ p

    fun padicPolySubstXP (f, pr, p : Padic.t list, pInt : int) : Padic.t list =
      let
        val deg = padicPolyDeg p
      in
        if deg < 0 then []
        else
          let
            val arr = Array.array (deg * pInt + 1, pZero (f, pr))
            fun fill (i, []) = ()
              | fill (i, c :: cs) = (Array.update (arr, i * pInt, c); fill (i + 1, cs))
            val () = fill (0, p)
          in
            padicPolyNorm (Array.foldr op:: [] arr)
          end
      end

    fun padicPolyPow (f, pr, a, n) =
      if n = 0 then [pOne (f, pr)]
      else if n = 1 then a
      else
        let val h = padicPolyPow (f, pr, a, n div 2)
            val h2 = padicPolyMul (f, pr, h, h)
        in if n mod 2 = 0 then h2 else padicPolyMul (f, pr, h2, a) end

    fun evalSeriesAtPadic (f : Padic.field, pr : int, ser : Rational.t PowerSeries.ser, v : Padic.t) : Padic.t =
      let
        val valn = PowerSeries.valuation ser
        val rp = PowerSeries.relPrec ser
        fun horner (k, acc) =
          if k < valn then acc
          else
            let val c = pFromRat (f, pr, PowerSeries.coeff (#ring ratCtx) (ser, k))
            in horner (k - 1, Padic.add (f, Padic.mul (f, acc, v), c)) end
        val base = horner (valn + rp - 1, pZero (f, pr))
      in
        if valn = 0 then base
        else Padic.mul (f, base, Padic.pow (f, v, IntInf.fromInt valn))
      end

    fun unitLogPadic (f : Padic.field, pr : int, x : Padic.t) : Padic.t =
      let
        val p = Padic.prime f
        val v = Padic.valuation x
        val pPow = Padic.pow (f, pFromInf (f, pr, p), IntInf.fromInt (~v))
      in
        Padic.log (f, Padic.mul (f, x, pPow))
      end
  in
    fun initPadic (f : Padic.field, w : Padic.t weierstrass, relPrec : int) : curve_padic =
      if relPrec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.initPadic", "relPrec must be >= 1")
      else
        let
          val ctx = #field (Padic.valuedFieldCtx (f, relPrec))
          val inv = invariantsCtx ctx w
        in
          {
            field = f,
            model = w,
            prec = relPrec,
            b2 = #b2 inv, b4 = #b4 inv, b6 = #b6 inv, b8 = #b8 inv,
            c4 = #c4 inv, c6 = #c6 inv, disc = #disc inv
          }
        end

    fun padicFrobenius (e : curve_q, p : IntInf.int, prec : int) : Padic.t vector vector =
      if IntInf.< (p, threeI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.Domain, "Ell.padicFrobenius", "requires odd prime p >= 3")
      else if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.padicFrobenius", "prec must be >= 1")
      else if IntInf.> (p, IntInf.fromInt 50000) orelse prec > 200 then
        MathError.raiseError (MathError.Budget, "Ell.padicFrobenius", "p or prec exceeds Kedlaya budget")
      else
        let
          val (eMin, chMin) = minimalModel e
        in
          if valRat (#disc eMin, p) <> SOME 0 then
            MathError.raiseError (MathError.Domain, "Ell.padicFrobenius", "curve must have good reduction at p")
          else
            let
              val pInt = IntInf.toInt p
              val logN = Int.max (1, Real.ceil (Math.ln (real (pInt * prec + 10)) / Math.ln (real pInt)))
              val nTerms = prec + 2 + logN
              val {u = uCh, r = rCh, ...} = chMin
              val vpU = case valRat (uCh, p) of SOME v => Int.abs v | NONE => 0
              val guard = 16 + 2 * vpU + (if pInt <= 3 then 2 * nTerms else nTerms + 4) + logN
              val workPrec = prec + guard
              val f = Padic.makeField p
              val a = pFromRat (f, workPrec, Rational./ (#b2 eMin, Rational.fromInt 4))
              val b = pFromRat (f, workPrec, Rational./ (#b4 eMin, Rational.fromInt 2))
              val c = pFromRat (f, workPrec, Rational./ (#b6 eMin, Rational.fromInt 4))
              val pPoly = [c, b, a, pOne (f, workPrec)]
              val dPPoly = padicPolyDeriv (f, workPrec, pPoly)
              val (_, uBz, vBz) = padicPolyGcdExt (f, workPrec, pPoly, dPPoly)
              val rPoly = padicPolyAdd (f, padicPolyMul (f, workPrec, uBz, pPoly), padicPolyMul (f, workPrec, vBz, dPPoly))
              val invR0 = Padic.inv (f, padicPolyLead rPoly)
              val uUnit = padicPolyScale (f, invR0, uBz)
              val vUnit = padicPolyScale (f, invR0, vBz)

              val qpPoly = padicPolySubstXP (f, workPrec, pPoly, pInt)
              val ppPoly = padicPolyPow (f, workPrec, pPoly, pInt)
              val delta = padicPolySub (f, ppPoly, qpPoly)
              val pPad = pFromInf (f, workPrec, p)
              val half = pFromRat (f, workPrec, Rational.make (oneI, twoI))
              val xDPoly = shiftPadic (f, workPrec, 1, dPPoly)

              fun reduceDeg (poly, rNow) =
                let
                  val m = padicPolyDeg poly
                in
                  if m < 2 then poly
                  else
                    let
                      val lc = padicPolyLead poly
                      val j = m - 2
                      val rmHalf = Padic.sub (f, pFromInt (f, workPrec, rNow), half)
                      val dpoly =
                        if j = 0 then
                          padicPolyScale (f, Padic.neg (f, rmHalf), dPPoly)
                        else
                          let val base = padicPolySub (f, padicPolyScale (f, pFromInt (f, workPrec, j), pPoly),
                                           padicPolyScale (f, rmHalf, xDPoly))
                          in shiftPadic (f, workPrec, j - 1, base) end
                      val dl = padicPolyLead dpoly
                      val poly' = padicPolySub (f, poly, padicPolyScale (f, Padic.divF (f, lc, dl), dpoly))
                    in
                      reduceDeg (poly', rNow)
                    end
                end

              fun redStep (polyDeg1, rNow) =
                let
                  val u0 = padicPolyMul (f, workPrec, polyDeg1, uUnit)
                  val v0 = padicPolyMul (f, workPrec, polyDeg1, vUnit)
                  val (qDiv, vRem) = padicPolyDivRem (f, workPrec, v0, pPoly)
                  val u1 = padicPolyAdd (f, u0, padicPolyMul (f, workPrec, qDiv, dPPoly))
                  val rmHalf = Padic.sub (f, pFromInt (f, workPrec, rNow), half)
                  val dvRem = padicPolyScale (f, Padic.inv (f, rmHalf), padicPolyDeriv (f, workPrec, vRem))
                  val nextA = padicPolyAdd (f, u1, dvRem)
                in
                  reduceDeg (nextA, rNow - 1)
                end

              fun coeffAt01 poly =
                let
                  fun atIdx i = if i < List.length poly then List.nth (poly, i) else pZero (f, workPrec)
                in
                  (atIdx 0, atIdx 1)
                end

              val bcArr = Array.array (nTerms, pZero (f, workPrec))
              val () = Array.update (bcArr, 0, pOne (f, workPrec))
              val () =
                let
                  fun fillK k =
                    if k >= nTerms then ()
                    else
                      let
                        val num = Rational.- (Rational.make (oneI, twoI), Rational.fromInt k)
                        val fac = pFromRat (f, workPrec, Rational./ (num, Rational.fromInt k))
                        val prev = Array.sub (bcArr, k - 1)
                      in
                        Array.update (bcArr, k, Padic.mul (f, prev, Padic.neg (f, fac)));
                        fillK (k + 1)
                      end
                in
                  fillK 1
                end

              val deltaPowArr = Array.array (nTerms, [])
              val () = Array.update (deltaPowArr, 0, [pOne (f, workPrec)])
              val () =
                let
                  fun fillD k =
                    if k >= nTerms then ()
                    else (Array.update (deltaPowArr, k, padicPolyMul (f, workPrec, Array.sub (deltaPowArr, k - 1), delta));
                          fillD (k + 1))
                in
                  fillD 1
                end

              fun runTopDown (shX : int) =
                let
                  val rStart = pInt * (nTerms - 1) + (pInt - 1) div 2
                  fun stepK (k, acc, curR) =
                    if k < 0 then acc
                    else
                      let
                        val rTarget = pInt * k + (pInt - 1) div 2
                        fun stepDown (a, rNow) =
                          if rNow <= rTarget then a
                          else stepDown (redStep (a, rNow), rNow - 1)
                        val accAtR = stepDown (acc, curR)
                        val cf = padicPolyScale (f, Padic.mul (f, pPad, Array.sub (bcArr, k)),
                          shiftPadic (f, workPrec, shX, Array.sub (deltaPowArr, k)))
                        val redCf = reduceDeg (cf, rTarget)
                        val acc' = padicPolyAdd (f, accAtR, redCf)
                      in
                        if k = 0 then
                          let fun fin (a, rNow) = if rNow <= 0 then a else fin (redStep (a, rNow), rNow - 1)
                          in fin (acc', rTarget) end
                        else stepK (k - 1, acc', rTarget)
                      end
                in
                  coeffAt01 (stepK (nTerms - 1, [], rStart))
                end

              val (f00, f10) = runTopDown (pInt - 1)
              val (f01, f11) = runTopDown (2 * pInt - 1)
              (* Conjugate F_min back by A = [[u^-1, r*u^-1], [0, u]]: F_e = A^-1 F_min A *)
              val uP = pFromRat (f, workPrec, uCh)
              val invUP = Padic.inv (f, uP)
              val rP = pFromRat (f, workPrec, rCh)
              val a01 = Padic.mul (f, rP, invUP)
              val m1_00 = Padic.mul (f, f00, invUP)
              val m1_01 = Padic.add (f, Padic.mul (f, f00, a01), Padic.mul (f, f01, uP))
              val m1_10 = Padic.mul (f, f10, invUP)
              val m1_11 = Padic.add (f, Padic.mul (f, f10, a01), Padic.mul (f, f11, uP))
              val g00 = Padic.sub (f, Padic.mul (f, uP, m1_00), Padic.mul (f, a01, m1_10))
              val g01 = Padic.sub (f, Padic.mul (f, uP, m1_01), Padic.mul (f, a01, m1_11))
              val g10 = Padic.mul (f, invUP, m1_10)
              val g11 = Padic.mul (f, invUP, m1_11)
              fun trunc x = Padic.changePrec (f, x, prec)
            in
              Vector.fromList [
                Vector.fromList [trunc g00, trunc g01],
                Vector.fromList [trunc g10, trunc g11]
              ]
            end
        end

    fun padicS2 (e : curve_q, p : IntInf.int, prec : int) : Padic.t =
      let
        val workPrec = prec + 2
        val f = Padic.makeField p
        val apVal = ap (e, p)
        val () =
          if IntInf.rem (apVal, p) = zeroI then
            MathError.raiseError (MathError.Domain, "Ell.padicS2", "prime p is supersingular; unit root does not exist")
          else ()
        val frob = padicFrobenius (e, p, workPrec)
        val f00 = Vector.sub (Vector.sub (frob, 0), 0)
        val f01 = Vector.sub (Vector.sub (frob, 0), 1)
        val apPad = pFromInf (f, workPrec, apVal)
        val discPad = Padic.sub (f, Padic.mul (f, apPad, apPad), pFromInf (f, workPrec, IntInf.* (fourI, p)))
        val sqrtD =
          case Padic.sqrtOpt (f, discPad) of
            SOME s => s
          | NONE => MathError.raiseError (MathError.Domain, "Ell.padicS2", "Frobenius polynomial has no root in Q_p")
        val twoPad = pFromInt (f, workPrec, 2)
        val r1 = Padic.divF (f, Padic.add (f, apPad, sqrtD), twoPad)
        val unitRoot = if Padic.valuation r1 = 0 then r1 else Padic.sub (f, apPad, r1)
        val s2Work = Padic.divF (f, f01, Padic.sub (f, unitRoot, f00))
      in
        Padic.changePrec (f, s2Work, prec)
      end

    fun padicLog (e : curve_q, p : IntInf.int, prec : int, pt : Rational.t point) : Padic.t =
      if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.NotPrime, "Ell.padicLog", "p must be prime")
      else if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.padicLog", "prec must be >= 1")
      else if prec > 200 then
        MathError.raiseError (MathError.Budget, "Ell.padicLog", "prec exceeds p-adic log budget (200)")
      else if not (isOnCurveCtx ratCtx (#model e, pt)) then
        MathError.raiseError (MathError.Domain, "Ell.padicLog", "point not on curve")
      else
        let
          val f = Padic.makeField p
          val (eMin, chMin) = minimalModel e
          val ptMin = changePointCtx ratCtx (pt, chMin)
        in
          case ptMin of
            Inf => pZero (f, prec)
          | Affine (xMin, yMin) =>
              let
                val wMin = #model eMin
                val inE1 =
                  case (valRat (xMin, p), valRat (yMin, p)) of
                    (SOME vx, SOME vy) => vx <= ~2 andalso vy <= ~3
                  | _ => false
                val (mInf, qPt) =
                  if inE1 then (oneI, ptMin)
                  else if IntInf.> (p, IntInf.fromInt 2500) then
                    MathError.raiseError (MathError.Budget, "Ell.padicLog",
                      "p exceeds p-adic log budget for points outside E_1 (2500)")
                  else
                    let
                      val multInf =
                        if valRat (#disc eMin, p) = SOME 0 then
                          let
                            val fq = FiniteField.init (p, 1)
                            val wFf = {
                              a1 = FiniteField.ofInt (fq, ratModP ("padicLog", #a1 wMin, p)),
                              a2 = FiniteField.ofInt (fq, ratModP ("padicLog", #a2 wMin, p)),
                              a3 = FiniteField.ofInt (fq, ratModP ("padicLog", #a3 wMin, p)),
                              a4 = FiniteField.ofInt (fq, ratModP ("padicLog", #a4 wMin, p)),
                              a6 = FiniteField.ofInt (fq, ratModP ("padicLog", #a6 wMin, p))
                            }
                          in
                            cardFf (NONE, initFf (fq, wFf))
                          end
                        else
                          let
                            val (lr, isSplit) = localRedDetailed (eMin, p)
                            val cp = IntInf.fromInt (#tamagawa lr)
                            val nsCard =
                              if #condExp lr = 1 then
                                if isSplit then IntInf.- (p, oneI) else IntInf.+ (p, oneI)
                              else p
                          in
                            IntInf.* (cp, nsCard)
                          end
                      val () =
                        if IntInf.> (multInf, IntInf.fromInt 2000) then
                          MathError.raiseError (MathError.Budget, "Ell.padicLog",
                            "reduction group multiple exceeds p-adic log budget (2000)")
                        else ()
                    in
                      (multInf, mulCtx ratCtx (wMin, ptMin, multInf))
                    end
                val pEff = if IntInf.> (p, IntInf.fromInt 1000) then 1000 else IntInf.toInt p
                val vm = case MathBits.valuation (mInf, p) of SOME (v, _) => v | NONE => 0
                val vu = case valRat (#u chMin, p) of SOME v => Int.abs v | NONE => 0
                val workPrec = prec + vm + vu + 14 + (prec div Int.max (1, pEff - 1))
                val serLen = Int.max (workPrec + 10, ((workPrec + 6) * (pEff - 1)) div Int.max (1, pEff - 2) + 12)
              in
                case qPt of
                  Inf => pZero (f, prec)
                | Affine (xq, yq) =>
                    let
                      val tRat = Rational.~ (Rational./ (xq, yq))
                      val tPad = pFromRat (f, workPrec, tRat)
                      val logSer = formalLog (eMin, serLen)
                      val logQ = evalSeriesAtPadic (f, workPrec, logSer, tPad)
                      val logMin = Padic.divF (f, logQ, pFromInf (f, workPrec, mInf))
                      (* z_e = u^-1 * z_min *)
                      val logE = Padic.divF (f, logMin, pFromRat (f, workPrec, #u chMin))
                    in
                      Padic.changePrec (f, logE, prec)
                    end
              end
        end

    fun precomputePadicHeightData (eIn : curve_q, p : IntInf.int, reqPrec : int) =
      if IntInf.> (p, IntInf.fromInt 50000) orelse reqPrec > 200 then
        MathError.raiseError (MathError.Budget, "Ell.padicHeight", "p or prec exceeds p-adic height budget")
      else
      let
        val (e, chMin) = minimalModel eIn
        val () =
          if valRat (#disc e, p) <> SOME 0 then
            MathError.raiseError (MathError.Domain, "Ell.padicHeight", "curve must have good reduction at p")
          else ()
        val f = Padic.makeField p
        val pInt = IntInf.toInt p
        val gr = globalRed e
        val tam = #tamagawaProd gr
        val w = #model e
        val fq = FiniteField.init (p, 1)
        val wFf = {
          a1 = FiniteField.ofInt (fq, ratModP ("padicHeight", #a1 w, p)),
          a2 = FiniteField.ofInt (fq, ratModP ("padicHeight", #a2 w, p)),
          a3 = FiniteField.ofInt (fq, ratModP ("padicHeight", #a3 w, p)),
          a4 = FiniteField.ofInt (fq, ratModP ("padicHeight", #a4 w, p)),
          a6 = FiniteField.ofInt (fq, ratModP ("padicHeight", #a6 w, p))
        }
        val nq = cardFf (NONE, initFf (fq, wFf))
        val multM = IntInf.quot (IntInf.* (nq, tam), FactorInt.gcd (nq, tam))
        val vpM = case MathBits.valuation (multM, p) of SOME (v, _) => v | NONE => 0
        val effPrec = reqPrec + 2 * vpM + 6
        val serLen = Int.max (effPrec + 6, (effPrec * (pInt - 1)) div Int.max (1, pInt - 2) + 8)
        val workPrec = effPrec + (serLen div Int.max (1, pInt - 1)) + 8

        val ratRing = #ring ratCtx
        fun mkRSer (v, cs) = PowerSeries.fromCoeffs ratRing {valuation = v, coeffs = Vector.fromList cs}
        fun rConstSer c = mkRSer (0, List.tabulate (serLen + 4, fn i => if i = 0 then c else Rational.zero))
        val mSer = serLen + 3
        val logSer = formalLog (e, mSer)
        val expZ = formalExp (e, mSer)
        val wZ = PowerSeries.compose ratCtx (formalW (e, mSer), expZ)
        val xZ = PowerSeries.divF ratCtx (expZ, wZ)
        val b2_12 = Rational./ (#b2 e, Rational.fromInt 12)
        val wpZ = PowerSeries.add ratRing (xZ, rConstSer b2_12)
        val oneOverZ2 = mkRSer (~2, List.tabulate (serLen + 2, fn i => if i = 0 then Rational.one else Rational.zero))
        val dZeta = PowerSeries.sub ratRing (oneOverZ2, wpZ)
        val int1 = PowerSeries.intFormal ratCtx dZeta
        val int2 = PowerSeries.intFormal ratCtx int1
        val sigWOverZ = PowerSeries.exp ratCtx int2
        val apVal = ap (e, p)
        val s2Prec = reqPrec + 2 * vpM + 4
        val s2Base =
          if IntInf.rem (apVal, p) = zeroI then pZero (f, s2Prec)
          else padicS2 (e, p, s2Prec)
        val s2Adj = Padic.sub (f, s2Base, pFromRat (f, s2Prec, b2_12))
      in
        {f = f, eMin = e, chMin = chMin, logSer = logSer, sigWOverZ = sigWOverZ,
         multM = multM, s2Adj = s2Adj, p = p, workPrec = workPrec}
      end

    fun evalPadicHeightWithData (d, prec : int, ptIn : Rational.t point) : Padic.t =
      let
        val f = #f d and p = #p d and workPrec = #workPrec d
        val e = #eMin d and chMin = #chMin d and multM = #multM d
        val pt = changePointCtx ratCtx (ptIn, chMin)
      in
        case pt of
          Inf => pZero (f, prec)
        | Affine _ =>
            (case orderQ (e, pt) of
               SOME _ => pZero (f, prec)
             | NONE =>
                 let val qPt = mulCtx ratCtx (#model e, pt, multM) in
                   case qPt of
                     Inf => pZero (f, prec)
                   | Affine (xq, yq) =>
                       let
                         val tPad = pFromRat (f, workPrec, Rational.~ (Rational./ (xq, yq)))
                         val zPad = evalSeriesAtPadic (f, workPrec, #logSer d, tPad)
                         val sigPad = Padic.mul (f, zPad, evalSeriesAtPadic (f, workPrec, #sigWOverZ d, zPad))
                         val logSig = unitLogPadic (f, workPrec, sigPad)
                         val dQ = Rational.den xq
                         val (_, vx) =
                           case MathBits.valuation (dQ, p) of
                             SOME pair => pair
                           | NONE => (0, dQ)
                         val logVx = unitLogPadic (f, workPrec, pFromInf (f, workPrec, vx))
                         val h1 = Padic.add (f, Padic.mul (f, pFromInt (f, workPrec, ~2), logSig), logVx)
                         val h2Neg = Padic.mul (f, zPad, zPad)
                         val hQ = Padic.add (f, h1, Padic.mul (f, #s2Adj d, h2Neg))
                         val mSq = pFromInf (f, workPrec, IntInf.* (multM, multM))
                       in
                         Padic.changePrec (f, Padic.divF (f, hQ, mSq), prec)
                       end
                 end)
      end

    fun padicHeight (e : curve_q, p : IntInf.int, prec : int, pt : Rational.t point) : Padic.t =
      if IntInf.< (p, threeI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.Domain, "Ell.padicHeight", "requires odd prime p >= 3")
      else if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.padicHeight", "prec must be >= 1")
      else if not (isOnCurveCtx ratCtx (#model e, pt)) then
        MathError.raiseError (MathError.Domain, "Ell.padicHeight", "point not on curve")
      else
        case pt of
          Inf => pZero (Padic.makeField p, prec)
        | Affine _ =>
            let val d = precomputePadicHeightData (e, p, prec)
            in evalPadicHeightWithData (d, prec, pt) end

    fun padicHeightMatrix (e : curve_q, p : IntInf.int, prec : int, pts : Rational.t point list)
          : Padic.t vector vector =
      if IntInf.< (p, threeI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.Domain, "Ell.padicHeightMatrix", "requires odd prime p >= 3")
      else if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.padicHeightMatrix", "prec must be >= 1")
      else if not (List.all (fn pt => isOnCurveCtx ratCtx (#model e, pt)) pts) then
        MathError.raiseError (MathError.Domain, "Ell.padicHeightMatrix", "point not on curve")
      else if List.null pts then Vector.fromList []
      else
        let
          val n = List.length pts
          val vec = Vector.fromList pts
          val matPrec = prec + 4
          val d = precomputePadicHeightData (e, p, matPrec)
          val f = #f d
          val calcPrec = #workPrec d
          val twoPad = pFromInt (f, calcPrec, 2)
          val arr = Array.tabulate (n, fn _ => Array.array (n, pZero (f, prec)))
          val hSelf = Vector.tabulate (n, fn i => evalPadicHeightWithData (d, calcPrec, Vector.sub (vec, i)))
          val () =
            List.app (fn i =>
              (Array.update (Array.sub (arr, i), i, Padic.changePrec (f, Vector.sub (hSelf, i), prec));
               List.app (fn j =>
                 if j > i then
                   let
                     val pi = Vector.sub (vec, i) and pj = Vector.sub (vec, j)
                     val hSum = evalPadicHeightWithData (d, calcPrec, addCtx ratCtx (#model e, pi, pj))
                     val num = Padic.sub (f, hSum, Padic.add (f, Vector.sub (hSelf, i), Vector.sub (hSelf, j)))
                     val bij = Padic.changePrec (f, Padic.divF (f, num, twoPad), prec)
                   in
                     Array.update (Array.sub (arr, i), j, bij);
                     Array.update (Array.sub (arr, j), i, bij)
                   end
                 else ()) (List.tabulate (n, fn k => k)))) (List.tabulate (n, fn k => k))
        in
          Vector.tabulate (n, fn i => Array.vector (Array.sub (arr, i)))
        end

    fun padicRegulator (e : curve_q, p : IntInf.int, prec : int, pts : Rational.t point list) : Padic.t =
      if IntInf.< (p, threeI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.Domain, "Ell.padicRegulator", "requires odd prime p >= 3")
      else if prec < 1 then
        MathError.raiseError (MathError.Precision, "Ell.padicRegulator", "prec must be >= 1")
      else if not (List.all (fn pt => isOnCurveCtx ratCtx (#model e, pt)) pts) then
        MathError.raiseError (MathError.Domain, "Ell.padicRegulator", "point not on curve")
      else
      let
        val f = Padic.makeField p
      in
        case pts of
          [] => pOne (f, prec)
        | [pt] => padicHeight (e, p, prec, pt)
        | _ =>
          let
            val n = List.length pts
            val workPrec = prec + 4
            val matV = padicHeightMatrix (e, p, workPrec, pts)
            val m = Array.tabulate (n, fn i =>
              Array.tabulate (n, fn j => Vector.sub (Vector.sub (matV, i), j)))
            val sign = ref (pOne (f, workPrec))
            fun elim k =
              if k >= n then true
              else
                let
                  fun findPivot (r, bestOpt) =
                    if r >= n then
                      (case bestOpt of SOME (br, _) => SOME br | NONE => NONE)
                    else
                      let val v = Array.sub (Array.sub (m, r), k) in
                        if Padic.isZero v then findPivot (r + 1, bestOpt)
                        else
                          let val vv = Padic.valuation v in
                            case bestOpt of
                              NONE => findPivot (r + 1, SOME (r, vv))
                            | SOME (_, bv) =>
                                if vv < bv then findPivot (r + 1, SOME (r, vv))
                                else findPivot (r + 1, bestOpt)
                          end
                      end
                in
                  case findPivot (k, NONE) of
                    NONE => false
                  | SOME piv =>
                      let
                        val () =
                          if piv <> k then
                            (let val tmp = Array.sub (m, k)
                             in Array.update (m, k, Array.sub (m, piv)); Array.update (m, piv, tmp);
                                sign := Padic.neg (f, !sign) end)
                          else ()
                        val pivVal = Array.sub (Array.sub (m, k), k)
                        fun subRow r =
                          if r >= n then ()
                          else
                            let
                              val fac = Padic.divF (f, Array.sub (Array.sub (m, r), k), pivVal)
                              fun upd c =
                                if c >= n then ()
                                else
                                  let val v = Padic.sub (f, Array.sub (Array.sub (m, r), c),
                                                Padic.mul (f, fac, Array.sub (Array.sub (m, k), c)))
                                  in Array.update (Array.sub (m, r), c, v); upd (c + 1) end
                            in
                              upd k; subRow (r + 1)
                            end
                        val () = subRow (k + 1)
                      in
                        elim (k + 1)
                      end
                end
          in
            if not (elim 0) then pZero (f, prec)
            else
              let
                fun prodDiag (k, acc) =
                  if k >= n then acc
                  else prodDiag (k + 1, Padic.mul (f, acc, Array.sub (Array.sub (m, k), k)))
              in
                Padic.changePrec (f, prodDiag (0, !sign), prec)
              end
          end
      end
  end
end
