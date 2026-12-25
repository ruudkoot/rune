(* Univariate rational function fields `K(x)` in canonical reduced form over
   any `RingCtx.field_ctx`.

   Implements: RAT_FUNC_CTX *)

structure RatFunc :> RAT_FUNC_CTX =
struct
  type 'a rfrac = {num : 'a PolyCtx.poly, den : 'a PolyCtx.poly}

  val zeroPolyList = []

  fun emptyPoly () : 'a PolyCtx.poly = Vector.fromList zeroPolyList

  fun onePoly (ctx : 'a RingCtx.field_ctx) : 'a PolyCtx.poly =
    Vector.fromList [#one (#ring ctx)]

  fun constPoly (ctx : 'a RingCtx.field_ctx) (c : 'a) : 'a PolyCtx.poly =
    let
      val r = #ring ctx
    in
      if #isZero r c then emptyPoly () else Vector.fromList [c]
    end

  fun zeroRF (ctx : 'a RingCtx.field_ctx) : 'a rfrac =
    {num = emptyPoly (), den = onePoly ctx}

  fun scalePoly (ctx : 'a RingCtx.field_ctx) (c : 'a, p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val r = #ring ctx
    in
      if #isZero r c orelse Vector.length p = 0 then emptyPoly ()
      else if #equal r (c, #one r) then p
      else PolyCtx.normalize r (Vector.map (fn ci => #mul r (c, ci)) p)
    end

  fun exactDiv (ctx : 'a RingCtx.field_ctx) (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    if PolyCtx.degree b <= 0 then
      if PolyCtx.degree b < 0 then
        MathError.raiseError (MathError.DivByZero, "RatFunc", "polynomial division by zero")
      else
        let
          val b0 = Vector.sub (b, 0)
        in
          if #equal (#ring ctx) (b0, #one (#ring ctx)) then a
          else scalePoly ctx (#inv ctx b0, a)
        end
    else
      let
        val (q, _) = PolyCtx.divRem ctx (a, b)
      in
        q
      end

  fun normalizeMonic (ctx : 'a RingCtx.field_ctx) (num : 'a PolyCtx.poly, den : 'a PolyCtx.poly) : 'a rfrac =
    let
      val r = #ring ctx
      val dn = Vector.length den
    in
      if Vector.length num = 0 then zeroRF ctx
      else
        let
          val lc = Vector.sub (den, dn - 1)
        in
          if #equal r (lc, #one r) then {num = num, den = den}
          else
            let
              val invLc = #inv ctx lc
              val n' = scalePoly ctx (invLc, num)
              val d' = scalePoly ctx (invLc, den)
            in
              {num = n', den = d'}
            end
        end
    end

  fun make (ctx : 'a RingCtx.field_ctx) (num0 : 'a PolyCtx.poly, den0 : 'a PolyCtx.poly) : 'a rfrac =
    let
      val r = #ring ctx
      val num = PolyCtx.normalize r num0
      val den = PolyCtx.normalize r den0
    in
      if Vector.length den = 0 then
        MathError.raiseError (MathError.DivByZero, "RatFunc.make", "rational function denominator is zero")
      else if Vector.length num = 0 then
        zeroRF ctx
      else
        let
          val g = PolyCtx.gcd ctx (num, den)
          val (nRed, dRed) =
            if PolyCtx.degree g <= 0 then (num, den)
            else (exactDiv ctx (num, g), exactDiv ctx (den, g))
        in
          normalizeMonic ctx (nRed, dRed)
        end
    end

  fun numerator (f : 'a rfrac) : 'a PolyCtx.poly = #num f

  fun denominator (f : 'a rfrac) : 'a PolyCtx.poly = #den f

  fun polyEqual (r : 'a RingCtx.ring_ctx) (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) : bool =
    let
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun loop i =
          if i >= na then true
          else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso loop (i + 1)
      in
        loop 0
      end
    end

  fun polyCompare (r : 'a RingCtx.ring_ctx) (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun loop i =
              if i < 0 then EQUAL
              else
                case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => loop (i - 1)
                | ord => ord
          in
            loop (na - 1)
          end
      | ord => ord
    end

  fun add (ctx : 'a RingCtx.field_ctx) (a : 'a rfrac, b : 'a rfrac) : 'a rfrac =
    let
      val r = #ring ctx
      val na = #num a
      val da = #den a
      val nb = #num b
      val db = #den b
    in
      if Vector.length na = 0 then b
      else if Vector.length nb = 0 then a
      else if polyEqual r (da, db) then
        make ctx (PolyCtx.add r (na, nb), da)
      else
        let
          val g = PolyCtx.gcd ctx (da, db)
        in
          if PolyCtx.degree g <= 0 then
            let
              val num = PolyCtx.add r (PolyCtx.mul r (na, db), PolyCtx.mul r (nb, da))
            in
              if Vector.length num = 0 then zeroRF ctx
              else normalizeMonic ctx (num, PolyCtx.mul r (da, db))
            end
          else
            let
              val da1 = exactDiv ctx (da, g)
              val db1 = exactDiv ctx (db, g)
              val t = PolyCtx.add r (PolyCtx.mul r (na, db1), PolyCtx.mul r (nb, da1))
            in
              if Vector.length t = 0 then zeroRF ctx
              else
                let
                  val h = PolyCtx.gcd ctx (t, g)
                  val (num', db') =
                    if PolyCtx.degree h <= 0 then (t, db)
                    else (exactDiv ctx (t, h), exactDiv ctx (db, h))
                in
                  normalizeMonic ctx (num', PolyCtx.mul r (da1, db'))
                end
            end
        end
    end

  fun neg (ctx : 'a RingCtx.field_ctx) (a : 'a rfrac) : 'a rfrac =
    {num = PolyCtx.neg (#ring ctx) (#num a), den = #den a}

  fun sub (ctx : 'a RingCtx.field_ctx) (a : 'a rfrac, b : 'a rfrac) : 'a rfrac =
    add ctx (a, neg ctx b)

  fun mul (ctx : 'a RingCtx.field_ctx) (a : 'a rfrac, b : 'a rfrac) : 'a rfrac =
    let
      val r = #ring ctx
      val na = #num a
      val da = #den a
      val nb = #num b
      val db = #den b
    in
      if Vector.length na = 0 orelse Vector.length nb = 0 then
        zeroRF ctx
      else
        let
          val g1 = PolyCtx.gcd ctx (na, db)
          val g2 = PolyCtx.gcd ctx (nb, da)
          val (na1, db1) =
            if PolyCtx.degree g1 <= 0 then (na, db)
            else (exactDiv ctx (na, g1), exactDiv ctx (db, g1))
          val (nb1, da1) =
            if PolyCtx.degree g2 <= 0 then (nb, da)
            else (exactDiv ctx (nb, g2), exactDiv ctx (da, g2))
        in
          normalizeMonic ctx (PolyCtx.mul r (na1, nb1), PolyCtx.mul r (da1, db1))
        end
    end

  fun inv (ctx : 'a RingCtx.field_ctx) (a : 'a rfrac) : 'a rfrac =
    if Vector.length (#num a) = 0 then
      MathError.raiseError (MathError.DivByZero, "RatFunc.inv", "inversion of zero rational function")
    else
      normalizeMonic ctx (#den a, #num a)

  fun divF (ctx : 'a RingCtx.field_ctx) (a : 'a rfrac, b : 'a rfrac) : 'a rfrac =
    if Vector.length (#num b) = 0 then
      MathError.raiseError (MathError.DivByZero, "RatFunc.divF", "division by zero rational function")
    else if Vector.length (#num a) = 0 then
      zeroRF ctx
    else
      mul ctx (a, inv ctx b)

  fun deriv (ctx : 'a RingCtx.field_ctx) (f : 'a rfrac) : 'a rfrac =
    let
      val r = #ring ctx
      val n = #num f
      val d = #den f
    in
      if Vector.length n = 0 then zeroRF ctx
      else
        let
          val dn = PolyCtx.deriv r n
          val dd = PolyCtx.deriv r d
        in
          if Vector.length dd = 0 then
            make ctx (dn, d)
          else
            let
              val g = PolyCtx.gcd ctx (d, dd)
              val (d0, dd0) =
                if PolyCtx.degree g <= 0 then (d, dd)
                else (exactDiv ctx (d, g), exactDiv ctx (dd, g))
              val rawNum = PolyCtx.sub r (PolyCtx.mul r (dn, d0), PolyCtx.mul r (n, dd0))
              val rawDen = PolyCtx.mul r (d, d0)
            in
              make ctx (rawNum, rawDen)
            end
        end
    end

  fun eval (ctx : 'a RingCtx.field_ctx) (f : 'a rfrac, v : 'a) : 'a =
    let
      val r = #ring ctx
      val dv = PolyCtx.eval r (#den f, v)
    in
      if #isZero r dv then
        MathError.raiseError (MathError.DivByZero, "RatFunc.eval", "denominator vanishes at evaluation point")
      else
        #divF ctx (PolyCtx.eval r (#num f, v), dv)
    end

  fun polyToString (r : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly) : string =
    let
      val d = PolyCtx.degree p
    in
      if d < 0 then #toString r (#zero r)
      else
        let
          fun fmtTerm (k, c) =
            let
              val cs = #toString r c
            in
              if k = 0 then cs
              else if k = 1 then
                if #equal r (c, #one r) then "x" else cs ^ "*x"
              else
                let val xp = "x^" ^ Int.toString k in
                  if #equal r (c, #one r) then xp else cs ^ "*" ^ xp
                end
            end
          fun collect (k, acc) =
            if k < 0 then String.concatWith " + " (List.rev acc)
            else
              let val ck = Vector.sub (p, k) in
                if #isZero r ck then collect (k - 1, acc)
                else collect (k - 1, fmtTerm (k, ck) :: acc)
              end
        in
          collect (d, [])
        end
    end

  fun rfracToString (ctx : 'a RingCtx.field_ctx) (f : 'a rfrac) : string =
    let
      val r = #ring ctx
      val n = #num f
      val d = #den f
    in
      if Vector.length n = 0 then #toString r (#zero r)
      else if PolyCtx.degree d = 0 andalso #equal r (Vector.sub (d, 0), #one r) then
        polyToString r n
      else
        let
          val ns =
            if PolyCtx.degree n <= 0 then polyToString r n
            else "(" ^ polyToString r n ^ ")"
          val ds =
            if PolyCtx.degree d <= 0 then polyToString r d
            else "(" ^ polyToString r d ^ ")"
        in
          ns ^ "/" ^ ds
        end
    end

  fun fieldCtx (ctx : 'a RingCtx.field_ctx) : 'a rfrac RingCtx.field_ctx =
    let
      val r = #ring ctx
      val zeroF = zeroRF ctx
      val oneF = {num = onePoly ctx, den = onePoly ctx}
      fun fromConst c =
        if #isZero r c then zeroF
        else {num = Vector.fromList [c], den = onePoly ctx}
      val ring : 'a rfrac RingCtx.ring_ctx = {
        name = "(" ^ #name r ^ ")(x)",
        isCommutative = #isCommutative r,
        characteristic = #characteristic r,
        zero = zeroF,
        one = oneF,
        isZero = fn f => Vector.length (#num f) = 0,
        equal = fn (a, b) =>
          polyEqual r (#num a, #num b) andalso polyEqual r (#den a, #den b),
        compare = fn (a, b) =>
          (case polyCompare r (#num a, #num b) of
             EQUAL => polyCompare r (#den a, #den b)
           | ord => ord),
        toString = rfracToString ctx,
        add = add ctx,
        sub = sub ctx,
        neg = neg ctx,
        mul = mul ctx,
        fromInt = fn k => fromConst (#fromInt r k),
        invOpt = fn f =>
          if Vector.length (#num f) = 0 then NONE
          else SOME (inv ctx f)
      }
    in
      {
        ring = ring,
        inv = inv ctx,
        divF = divF ctx,
        fromRational = fn q => fromConst (#fromRational ctx q)
      }
    end

  fun bestApprPade {series : Rational.t vector, numDeg : int, denDeg : int} : RatPoly.t * RatPoly.t =
    if numDeg < 0 orelse denDeg < 0 then
      MathError.raiseError (MathError.Domain, "RatFunc.bestApprPade", "degrees must be >= 0")
    else if Vector.length series < numDeg + denDeg + 1 then
      MathError.raiseError (MathError.Precision, "RatFunc.bestApprPade",
        "series length must be >= numDeg + denDeg + 1")
    else
      let
        val total = numDeg + denDeg + 1
        val sPoly = RatPoly.fromCoeffs (Vector.tabulate (total, fn i => Vector.sub (series, i)))
      in
        if RatPoly.isZero sPoly then (RatPoly.zero, RatPoly.one)
        else
          let
            val xPow = RatPoly.fromCoeffs (Vector.tabulate (total + 1, fn i =>
              if i = total then Rational.one else Rational.zero))
            fun euclid (r0, r1, t0, t1) =
              if RatPoly.degree r1 <= numDeg then (r1, t1)
              else
                let
                  val (q, r2) = RatPoly.divRem (r0, r1)
                  val t2 = RatPoly.sub (t0, RatPoly.mul (q, t1))
                in
                  euclid (r1, r2, t1, t2)
                end
            val (pRaw, qRaw) = euclid (xPow, sPoly, RatPoly.zero, RatPoly.one)
            val g = RatPoly.gcd (pRaw, qRaw)
            val (pRed, _) =
              if RatPoly.degree g > 0 then RatPoly.divRem (pRaw, g) else (pRaw, RatPoly.zero)
            val (qRed, _) =
              if RatPoly.degree g > 0 then RatPoly.divRem (qRaw, g) else (qRaw, RatPoly.zero)
            val q0 = RatPoly.coeff (qRed, 0)
            val degOk = RatPoly.degree pRed <= numDeg andalso RatPoly.degree qRed <= denDeg
            val diff = RatPoly.sub (pRed, RatPoly.mul (qRed, sPoly))
            fun matchesSeries i =
              if i >= total then true
              else if not (Rational.isZero (RatPoly.coeff (diff, i))) then false
              else matchesSeries (i + 1)
          in
            if Rational.isZero q0 orelse not degOk orelse not (matchesSeries 0) then
              MathError.raiseError (MathError.Singular, "RatFunc.bestApprPade",
                "degenerate Pade block")
            else
              let
                val invQ0 = Rational.inv q0
              in
                (RatPoly.scale (invQ0, pRed), RatPoly.scale (invQ0, qRed))
              end
          end
      end
end
