(* Generic univariate polynomials over static `RING` functors (`PolyFn`) and
   runtime `RingCtx` / `FieldCtx` / `FiniteFieldCtx` dictionaries (`PolyCtx`),
   with finite-field factorization (SQF, DDF, Cantor-Zassenhaus, cyclotomic),
   Rabin irreducibility testing, root finding, and radix-2 complex ball FFT.

   Implements: POLY_CTX *)

structure PolyCtx :> POLY_CTX =
struct
  type 'a poly = 'a vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Core arithmetic over RingCtx / FieldCtx ---- *)

  fun normalize (ctx : 'a RingCtx.ring_ctx) (cs : 'a vector) : 'a poly =
    let
      fun findTop i =
        if i < 0 then ~1
        else if #isZero ctx (Vector.sub (cs, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length cs - 1)
    in
      if top < 0 then Vector.fromList []
      else if top = Vector.length cs - 1 then cs
      else Vector.tabulate (top + 1, fn i => Vector.sub (cs, i))
    end

  fun normalizeArr (ctx : 'a RingCtx.ring_ctx) (arr : 'a array, len : int) : 'a poly =
    let
      fun findTop i =
        if i < 0 then ~1
        else if #isZero ctx (Array.sub (arr, i)) then findTop (i - 1)
        else i
      val top = findTop (len - 1)
    in
      if top < 0 then Vector.fromList []
      else Vector.tabulate (top + 1, fn i => Array.sub (arr, i))
    end

  fun degree (p : 'a poly) : int = Vector.length p - 1

  fun coeffAt (ctx : 'a RingCtx.ring_ctx) (p : 'a poly, i : int) : 'a =
    if i < 0 orelse i >= Vector.length p then #zero ctx else Vector.sub (p, i)

  fun leadAt (ctx : 'a RingCtx.ring_ctx) (p : 'a poly) : 'a =
    let
      val n = Vector.length p
    in
      if n = 0 then #zero ctx else Vector.sub (p, n - 1)
    end

  fun isZeroPoly (p : 'a poly) : bool = Vector.length p = 0

  fun constPoly (ctx : 'a RingCtx.ring_ctx) (c : 'a) : 'a poly =
    if #isZero ctx c then Vector.fromList [] else Vector.fromList [c]

  fun add (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 then normalize ctx b
      else if nb = 0 then normalize ctx a
      else
        let
          val n = Int.max (na, nb)
        in
          normalize ctx (Vector.tabulate (n, fn i =>
            #add ctx (coeffAt ctx (a, i), coeffAt ctx (b, i))))
        end
    end

  fun sub (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if nb = 0 then normalize ctx a
      else if na = 0 then normalize ctx (Vector.map (#neg ctx) b)
      else
        let
          val n = Int.max (na, nb)
        in
          normalize ctx (Vector.tabulate (n, fn i =>
            #sub ctx (coeffAt ctx (a, i), coeffAt ctx (b, i))))
        end
    end

  fun neg (ctx : 'a RingCtx.ring_ctx) (a : 'a poly) : 'a poly =
    normalize ctx (Vector.map (#neg ctx) a)

  fun scale (ctx : 'a RingCtx.ring_ctx) (c : 'a, a : 'a poly) : 'a poly =
    if #isZero ctx c orelse isZeroPoly a then Vector.fromList []
    else normalize ctx (Vector.map (fn ci => #mul ctx (c, ci)) a)

  fun mulSchoolbook (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
      else
        let
          val len = na + nb - 1
          val arr = Array.array (len, #zero ctx)
          fun outer i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= nb then ()
                  else
                    let
                      val idx = i + j
                      val cur = Array.sub (arr, idx)
                    in
                      Array.update (arr, idx, #add ctx (cur, #mul ctx (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if #isZero ctx ai then outer (i + 1)
                else (inner 0; outer (i + 1))
              end
          val () = outer 0
        in
          normalizeArr ctx (arr, len)
        end
    end

  fun slicePoly (ctx : 'a RingCtx.ring_ctx) (v : 'a poly, lo : int, hi : int) : 'a poly =
    if hi <= lo then Vector.fromList []
    else normalize ctx (Vector.tabulate (hi - lo, fn i => Vector.sub (v, lo + i)))

  fun mul (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : 'a poly =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then Vector.fromList []
      else if na = 1 then scale ctx (Vector.sub (a, 0), b)
      else if nb = 1 then
        (* Preserve non-commutative right multiplication if ring is non-commutative *)
        let
          val b0 = Vector.sub (b, 0)
        in
          normalize ctx (Vector.map (fn ai => #mul ctx (ai, b0)) a)
        end
      else if not (#isCommutative ctx) orelse Int.min (na, nb) < 24 then
        mulSchoolbook ctx (a, b)
      else
        let
          val k = Int.max (na, nb) div 2
          val a0 = slicePoly ctx (a, 0, Int.min (na, k))
          val a1 = if na > k then slicePoly ctx (a, k, na) else Vector.fromList []
          val b0 = slicePoly ctx (b, 0, Int.min (nb, k))
          val b1 = if nb > k then slicePoly ctx (b, k, nb) else Vector.fromList []
          val z0 = mul ctx (a0, b0)
          val z2 = mul ctx (a1, b1)
          val z1 = sub ctx (sub ctx (mul ctx (add ctx (a0, a1), add ctx (b0, b1)), z0), z2)
          val len = na + nb - 1
          val arr = Array.array (len, #zero ctx)
          fun addAt (p : 'a poly, off : int) =
            let
              val np = Vector.length p
              fun loop i =
                if i >= np then ()
                else
                  let val idx = off + i in
                    Array.update (arr, idx, #add ctx (Array.sub (arr, idx), Vector.sub (p, i)));
                    loop (i + 1)
                  end
            in
              loop 0
            end
          val () = addAt (z0, 0)
          val () = addAt (z1, k)
          val () = addAt (z2, 2 * k)
        in
          normalizeArr ctx (arr, len)
        end
    end

  fun divRem (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, b0 : 'a poly) : 'a poly * 'a poly =
    let
      val r = #ring fctx
      val a = normalize r a0
      val b = normalize r b0
      val db = degree b
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "PolyCtx.divRem", "polynomial division by zero")
      else
        let
          val da = degree a
        in
          if da < db then (Vector.fromList [], a)
          else if db = 0 then
            let
              val invLc = #inv fctx (Vector.sub (b, 0))
            in
              (scale r (invLc, a), Vector.fromList [])
            end
          else
            let
              val invLcB = #inv fctx (Vector.sub (b, db))
              val rArr = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
              val qLen = da - db + 1
              val qArr = Array.array (qLen, #zero r)
              fun step k =
                if k < db then ()
                else
                  let
                    val ck = Array.sub (rArr, k)
                  in
                    if #isZero r ck then step (k - 1)
                    else
                      let
                        val qk = #mul r (ck, invLcB)
                        val sh = k - db
                        val () = Array.update (qArr, sh, qk)
                        fun subLoop j =
                          if j > db then ()
                          else
                            let
                              val idx = sh + j
                            in
                              Array.update (rArr, idx,
                                #sub r (Array.sub (rArr, idx), #mul r (qk, Vector.sub (b, j))));
                              subLoop (j + 1)
                            end
                      in
                        subLoop 0;
                        step (k - 1)
                      end
                  end
              val () = step da
            in
              (normalizeArr r (qArr, qLen), normalizeArr r (rArr, db))
            end
        end
    end

  fun makeMonic (fctx : 'a RingCtx.field_ctx) (p : 'a poly) : 'a poly =
    let
      val r = #ring fctx
    in
      if isZeroPoly p then p
      else
        let
          val lc = leadAt r p
        in
          if #equal r (lc, #one r) then p
          else scale r (#inv fctx lc, p)
        end
    end

  fun exactDiv (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, b0 : 'a poly) : 'a poly option =
    let
      val r = #ring fctx
      val b = normalize r b0
    in
      if isZeroPoly b then NONE
      else
        let
          val (q, rem) = divRem fctx (a0, b)
        in
          if isZeroPoly rem then SOME q else NONE
        end
    end

  fun gcd (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, b0 : 'a poly) : 'a poly =
    let
      val r = #ring fctx
      fun go (x0, y0) =
        if isZeroPoly y0 then makeMonic fctx x0
        else
          let
            val (_, rem) = divRem fctx (x0, y0)
          in
            go (y0, rem)
          end
    in
      go (normalize r a0, normalize r b0)
    end

  fun lcm (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, b0 : 'a poly) : 'a poly =
    let
      val r = #ring fctx
      val a = normalize r a0
      val b = normalize r b0
    in
      if isZeroPoly a orelse isZeroPoly b then Vector.fromList []
      else
        let
          val g = gcd fctx (a, b)
          val (q, _) = divRem fctx (a, g)
        in
          makeMonic fctx (mul r (q, b))
        end
    end

  fun gcdExt (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, b0 : 'a poly)
        : {g : 'a poly, u : 'a poly, v : 'a poly} =
    let
      val r = #ring fctx
      val oneP = constPoly r (#one r)
      val zeroP = Vector.fromList []
      fun go (r0, r1, s0, s1, t0, t1) =
        if isZeroPoly r1 then
          if isZeroPoly r0 then {g = zeroP, u = zeroP, v = zeroP}
          else
            let
              val invLc = #inv fctx (leadAt r r0)
            in
              {g = scale r (invLc, r0),
               u = scale r (invLc, s0),
               v = scale r (invLc, t0)}
            end
        else
          let
            val (q, r2) = divRem fctx (r0, r1)
            val s2 = sub r (s0, mul r (q, s1))
            val t2 = sub r (t0, mul r (q, t1))
          in
            go (r1, r2, s1, s2, t1, t2)
          end
    in
      go (normalize r a0, normalize r b0, oneP, zeroP, zeroP, oneP)
    end

  fun powMod (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, e : IntInf.int, modulus0 : 'a poly) : 'a poly =
    let
      val r = #ring fctx
      val modulus = normalize r modulus0
      val dm = degree modulus
    in
      if dm < 0 then
        MathError.raiseError (MathError.DivByZero, "PolyCtx.powMod", "zero polynomial modulus")
      else if dm = 0 then Vector.fromList []
      else
        let
          val aMod = #2 (divRem fctx (normalize r a0, modulus))
          fun binPow (base, k, acc) =
            if k = zeroI then acc
            else
              let
                val acc' =
                  if IntInf.andb (k, oneI) <> zeroI then #2 (divRem fctx (mul r (acc, base), modulus))
                  else acc
                val nextK = IntInf.~>> (k, 0w1)
              in
                if nextK = zeroI then acc'
                else binPow (#2 (divRem fctx (mul r (base, base), modulus)), nextK, acc')
              end
          val oneP = constPoly r (#one r)
        in
          if IntInf.< (e, zeroI) then
            let
              val {g, u, ...} = gcdExt fctx (aMod, modulus)
            in
              if degree g <> 0 then
                MathError.raiseError (MathError.DivByZero, "PolyCtx.powMod",
                  "polynomial is not invertible modulo modulus")
              else
                binPow (#2 (divRem fctx (u, modulus)), IntInf.~ e, oneP)
            end
          else
            binPow (aMod, e, oneP)
        end
    end

  fun resultant (fctx : 'a RingCtx.field_ctx) (a0 : 'a poly, b0 : 'a poly) : 'a =
    let
      val r = #ring fctx
      fun powField (c, k) = RingCtx.pow r (c, IntInf.fromInt k)
      fun go (a, b, acc) =
        let
          val da = degree a
          val db = degree b
        in
          if da < 0 orelse db < 0 then #zero r
          else if da = 0 andalso db = 0 then acc
          else if da = 0 then #mul r (acc, powField (leadAt r a, db))
          else if db = 0 then #mul r (acc, powField (leadAt r b, da))
          else if da < db then
            let
              val acc' = if (da * db) mod 2 = 1 then #neg r acc else acc
            in
              go (b, a, acc')
            end
          else
            let
              val (_, rem) = divRem fctx (a, b)
            in
              if isZeroPoly rem then #zero r
              else
                let
                  val dr = degree rem
                  val acc' = if (da * db) mod 2 = 1 then #neg r acc else acc
                  val fac = powField (leadAt r b, da - dr)
                in
                  go (b, rem, #mul r (acc', fac))
                end
            end
        end
    in
      go (normalize r a0, normalize r b0, #one r)
    end

  fun deriv (ctx : 'a RingCtx.ring_ctx) (p : 'a poly) : 'a poly =
    let
      val n = Vector.length p
    in
      if n <= 1 then Vector.fromList []
      else
        normalize ctx (Vector.tabulate (n - 1, fn i =>
          #mul ctx (#fromInt ctx (IntInf.fromInt (i + 1)), Vector.sub (p, i + 1))))
    end

  fun disc (fctx : 'a RingCtx.field_ctx) (p0 : 'a poly) : 'a =
    let
      val r = #ring fctx
      val p = normalize r p0
      val d = degree p
    in
      if d <= 0 then #zero r
      else if d = 1 then #one r
      else
        let
          val dp = deriv r p
        in
          if isZeroPoly dp then #zero r
          else
            let
              val res = resultant fctx (p, dp)
              val resS = if ((d * (d - 1)) div 2) mod 2 = 1 then #neg r res else res
              val k = degree dp
              val expDiff = d - 2 - k
            in
              if expDiff = ~1 then #divF fctx (resS, leadAt r p)
              else if expDiff = 0 then resS
              else #mul r (resS, RingCtx.pow r (leadAt r p, IntInf.fromInt expDiff))
            end
        end
    end

  fun eval (ctx : 'a RingCtx.ring_ctx) (p : 'a poly, v : 'a) : 'a =
    let
      val n = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, #add ctx (Vector.sub (p, i), #mul ctx (acc, v)))
    in
      go (n - 1, #zero ctx)
    end

  fun compose (ctx : 'a RingCtx.ring_ctx) (p0 : 'a poly, q0 : 'a poly) : 'a poly =
    let
      val p = normalize ctx p0
      val q = normalize ctx q0
      val n = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, add ctx (constPoly ctx (Vector.sub (p, i)), mul ctx (acc, q)))
    in
      go (n - 1, Vector.fromList [])
    end

  fun interpolate (fctx : 'a RingCtx.field_ctx) (xs : 'a vector, ys : 'a vector) : 'a poly =
    let
      val r = #ring fctx
      val n = Vector.length xs
    in
      if n <> Vector.length ys then
        MathError.raiseError (MathError.Domain, "PolyCtx.interpolate",
          "xs and ys vectors must have the same length")
      else if n = 0 then Vector.fromList []
      else
        let
          val dd = Array.tabulate (n, fn i => Vector.sub (ys, i))
          fun stage j =
            if j >= n then ()
            else
              let
                fun inner i =
                  if i < j then ()
                  else
                    let
                      val dx = #sub r (Vector.sub (xs, i), Vector.sub (xs, i - j))
                    in
                      if #isZero r dx then
                        MathError.raiseError (MathError.Domain, "PolyCtx.interpolate",
                          "duplicate abscissa in interpolation nodes")
                      else
                        let
                          val num = #sub r (Array.sub (dd, i), Array.sub (dd, i - 1))
                        in
                          Array.update (dd, i, #divF fctx (num, dx));
                          inner (i - 1)
                        end
                    end
              in
                inner (n - 1);
                stage (j + 1)
              end
          val () = stage 1
          fun build (k, acc) =
            if k < 0 then acc
            else
              let
                val lin = normalize r (Vector.fromList [#neg r (Vector.sub (xs, k)), #one r])
              in
                build (k - 1, add r (mul r (acc, lin), constPoly r (Array.sub (dd, k))))
              end
        in
          build (n - 2, constPoly r (Array.sub (dd, n - 1)))
        end
    end

  fun fromRoots (ctx : 'a RingCtx.ring_ctx) (rs : 'a list) : 'a poly =
    let
      val vec = Vector.fromList rs
      fun prodTree (lo, hi) =
        if hi <= lo then constPoly ctx (#one ctx)
        else if hi - lo = 1 then
          normalize ctx (Vector.fromList [#neg ctx (Vector.sub (vec, lo)), #one ctx])
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            mul ctx (prodTree (lo, mid), prodTree (mid, hi))
          end
    in
      prodTree (0, Vector.length vec)
    end

  fun polyEqual (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : bool =
    let
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else #equal ctx (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun polyCompare (ctx : 'a RingCtx.ring_ctx) (a : 'a poly, b : 'a poly) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i < 0 then EQUAL
              else
                case #compare ctx (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i - 1)
                | ord => ord
          in
            go (na - 1)
          end
      | ord => ord
    end

  fun polyToString (ctx : 'a RingCtx.ring_ctx) (p : 'a poly) : string =
    let
      val d = degree p
    in
      if d < 0 then #toString ctx (#zero ctx)
      else
        let
          fun fmtTerm (k, c) =
            let
              val cs = #toString ctx c
            in
              if k = 0 then cs
              else if k = 1 then
                if #equal ctx (c, #one ctx) then "x" else cs ^ "*x"
              else
                let val xp = "x^" ^ Int.toString k in
                  if #equal ctx (c, #one ctx) then xp else cs ^ "*" ^ xp
                end
            end
          fun collect (k, acc) =
            if k < 0 then String.concatWith " + " (List.rev acc)
            else
              let val ck = Vector.sub (p, k) in
                if #isZero ctx ck then collect (k - 1, acc)
                else collect (k - 1, fmtTerm (k, ck) :: acc)
              end
        in
          collect (d, [])
        end
    end

  fun polyRingCtx (ctx : 'a RingCtx.ring_ctx) : 'a poly RingCtx.ring_ctx = {
    name = #name ctx ^ "[x]",
    isCommutative = #isCommutative ctx,
    characteristic = #characteristic ctx,
    zero = Vector.fromList [],
    one = constPoly ctx (#one ctx),
    isZero = fn p => Vector.length (normalize ctx p) = 0,
    equal = fn (a, b) => polyEqual ctx (normalize ctx a, normalize ctx b),
    compare = fn (a, b) => polyCompare ctx (normalize ctx a, normalize ctx b),
    toString = fn p => polyToString ctx (normalize ctx p),
    add = add ctx,
    sub = sub ctx,
    neg = neg ctx,
    mul = mul ctx,
    fromInt = fn n => constPoly ctx (#fromInt ctx n),
    invOpt = fn p0 =>
      let
        val p = normalize ctx p0
      in
        if degree p = 0 then
          case #invOpt ctx (Vector.sub (p, 0)) of
            SOME u => SOME (constPoly ctx u)
          | NONE => NONE
        else NONE
      end
  }

  fun factorSqfField (fctx : 'a RingCtx.field_ctx) (p0 : 'a poly) : ('a poly * int) list =
    let
      val r = #ring fctx
      val p = normalize r p0
    in
      if isZeroPoly p then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorSqfField", "cannot factor zero polynomial")
      else if degree p = 0 then []
      else
        let
          val f = makeMonic fctx p
          val df = deriv r f
        in
          if isZeroPoly df then
            [(f, 1)]
          else
            let
              val c = gcd fctx (f, df)
              val (w, _) = divRem fctx (f, c)
              fun loop (curW, curC, i, acc) =
                if degree curW <= 0 then
                  if degree curC > 0 then List.rev ((makeMonic fctx curC, i) :: acc)
                  else List.rev acc
                else
                  let
                    val y = gcd fctx (curW, curC)
                    val (z, _) = divRem fctx (curW, y)
                    val acc' = if degree z > 0 then (makeMonic fctx z, i) :: acc else acc
                    val (nextC, _) = divRem fctx (curC, y)
                  in
                    loop (y, nextC, i + 1, acc')
                  end
            in
              loop (w, c, 1, [])
            end
        end
    end

  fun polyEuclideanCtx (fctx : 'a RingCtx.field_ctx) : 'a poly RingCtx.euclidean_ctx =
    let
      val r = #ring fctx
      val pRing = polyRingCtx r
    in
      {
        ring = pRing,
        exactDiv = fn (a, b) =>
          if isZeroPoly (normalize r b) then NONE
          else
            let
              val (q, rem) = divRem fctx (a, b)
            in
              if isZeroPoly rem then SOME q else NONE
            end,
        unitNormal = fn p0 =>
          let
            val p = normalize r p0
          in
            if isZeroPoly p then {unitPart = #one pRing, canonical = Vector.fromList []}
            else {unitPart = constPoly r (leadAt r p), canonical = makeMonic fctx p}
          end,
        divRem = divRem fctx,
        gcd = gcd fctx,
        gcdExt = gcdExt fctx
      }
    end

  fun algExtFieldCtx (fctx : 'a RingCtx.field_ctx) (modulus0 : 'a poly, varName : string)
        : 'a poly RingCtx.field_ctx =
    let
      val r = #ring fctx
      val modulus = makeMonic fctx (normalize r modulus0)
      val d = degree modulus
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "PolyCtx.algExtFieldCtx",
          "defining polynomial must have degree >= 1")
      else
        let
          fun red p = #2 (divRem fctx (normalize r p, modulus))
          fun invElem a0 =
            let
              val a = red a0
            in
              if isZeroPoly a then
                MathError.raiseError (MathError.DivByZero, "PolyCtx.algExtFieldCtx.inv",
                  "division by zero in algebraic extension")
              else
                let
                  val {g, u, ...} = gcdExt fctx (a, modulus)
                in
                  if degree g = 0 then red u
                  else
                    MathError.raiseError (MathError.NotIrreducible, "PolyCtx.algExtFieldCtx.inv",
                      "zero divisor encountered: defining polynomial is reducible")
                end
            end
          fun invElemOpt a0 =
            let
              val a = red a0
            in
              if isZeroPoly a then NONE
              else
                let
                  val {g, u, ...} = gcdExt fctx (a, modulus)
                in
                  if degree g = 0 then SOME (red u) else NONE
                end
            end
          fun fmtElem a0 =
            let
              val a = red a0
              val da = degree a
            in
              if da < 0 then #toString r (#zero r)
              else
                let
                  fun fmtTerm (k, c) =
                    let
                      val cs = #toString r c
                    in
                      if k = 0 then cs
                      else if k = 1 then
                        if #equal r (c, #one r) then varName else cs ^ "*" ^ varName
                      else
                        let val vp = varName ^ "^" ^ Int.toString k in
                          if #equal r (c, #one r) then vp else cs ^ "*" ^ vp
                        end
                    end
                  fun collect (k, acc) =
                    if k < 0 then String.concatWith " + " (List.rev acc)
                    else
                      let val ck = Vector.sub (a, k) in
                        if #isZero r ck then collect (k - 1, acc)
                        else collect (k - 1, fmtTerm (k, ck) :: acc)
                      end
                in
                  collect (da, [])
                end
            end
          val extRing : 'a poly RingCtx.ring_ctx = {
            name = #name r ^ "(" ^ varName ^ ")",
            isCommutative = true,
            characteristic = #characteristic r,
            zero = Vector.fromList [],
            one = constPoly r (#one r),
            isZero = fn a => isZeroPoly (red a),
            equal = fn (a, b) => polyEqual r (red a, red b),
            compare = fn (a, b) => polyCompare r (red a, red b),
            toString = fmtElem,
            add = fn (a, b) => red (add r (a, b)),
            sub = fn (a, b) => red (sub r (a, b)),
            neg = fn a => red (neg r a),
            mul = fn (a, b) => red (mul r (a, b)),
            fromInt = fn n => constPoly r (#fromInt r n),
            invOpt = invElemOpt
          }
        in
          {
            ring = extRing,
            inv = invElem,
            divF = fn (a, b) => red (mul r (red a, invElem b)),
            fromRational = fn q => constPoly r (#fromRational fctx q)
          }
        end
    end

  (* ---- Finite-field factorization and roots ---- *)

  fun sortPolyPairs (ctx : 'a RingCtx.ring_ctx) (xs : ('a poly * int) list) : ('a poly * int) list =
    let
      fun cmp ((p1, e1), (p2, e2)) =
        case polyCompare ctx (p1, p2) of
          EQUAL => Int.compare (e1, e2)
        | ord => ord
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], ys) = ys
        | merge (xs0, []) = xs0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [a] = [a]
        | msort l =
            let val (a, b) = split l in merge (msort a, msort b) end
    in
      msort xs
    end

  fun factorSqf (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a poly) : ('a poly * int) list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val p = normalize r p0
    in
      if isZeroPoly p then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorSqf", "cannot factor zero polynomial")
      else if degree p = 0 then []
      else
        let
          val fMonic = makeMonic fctx p
          val pChar = #prime ffctx
          val nExt = #degree ffctx
          fun pRoot (g : 'a poly) : 'a poly =
            let
              val pInt = IntInf.toInt pChar
              val dg = degree g
              val dOut = dg div pInt
            in
              normalize r (Vector.tabulate (dOut + 1, fn k =>
                #frobenius ffctx (Vector.sub (g, k * pInt), nExt - 1)))
            end
          fun mergeExps (xs : ('a poly * int) list, ys : ('a poly * int) list) : ('a poly * int) list =
            let
              fun insert ((g, e), []) = [(g, e)]
                | insert ((g, e), (g0, e0) :: rest) =
                    if e < e0 then (g, e) :: (g0, e0) :: rest
                    else if e = e0 then (mul r (g, g0), e) :: rest
                    else (g0, e0) :: insert ((g, e), rest)
            in
              List.foldl insert xs ys
            end
          fun sqfRec (f : 'a poly) : ('a poly * int) list =
            if degree f <= 0 then []
            else
              let
                val df = deriv r f
              in
                if isZeroPoly df then
                  let
                    val pInt = IntInf.toInt pChar
                  in
                    List.map (fn (g, e) => (g, e * pInt)) (sqfRec (pRoot f))
                  end
                else
                  let
                    val c = gcd fctx (f, df)
                    val (w, _) = divRem fctx (f, c)
                    fun loop (curW, curC, i, acc) =
                      if degree curW <= 0 then (curC, List.rev acc)
                      else
                        let
                          val y = gcd fctx (curW, curC)
                          val (z, _) = divRem fctx (curW, y)
                          val acc' = if degree z > 0 then (z, i) :: acc else acc
                          val (nextC, _) = divRem fctx (curC, y)
                        in
                          loop (y, nextC, i + 1, acc')
                        end
                    val (remC, sqfParts) = loop (w, c, 1, [])
                    val pParts =
                      if degree remC <= 0 then []
                      else
                        let
                          val pInt = IntInf.toInt pChar
                        in
                          List.map (fn (g, e) => (g, e * pInt)) (sqfRec (pRoot remC))
                        end
                  in
                    mergeExps (sqfParts, pParts)
                  end
              end
        in
          sqfRec fMonic
        end
    end

  fun factorDdf (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a poly) : ('a poly * int) list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val p = normalize r p0
    in
      if isZeroPoly p then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorDdf", "cannot factor zero polynomial")
      else if degree p = 0 then []
      else
        let
          val q = #order ffctx
          val xPoly = normalize r (Vector.fromList [#zero r, #one r])
          fun loop (curF, h, d, acc) =
            let
              val df = degree curF
            in
              if df <= 0 then List.rev acc
              else if df < 2 * d then List.rev ((curF, df) :: acc)
              else
                let
                  val hNext = powMod fctx (h, q, curF)
                  val g = gcd fctx (curF, sub r (hNext, xPoly))
                in
                  if degree g > 0 then
                    let
                      val (curFNext, _) = divRem fctx (curF, g)
                      val hMod =
                        if degree curFNext <= 0 then Vector.fromList []
                        else #2 (divRem fctx (hNext, curFNext))
                    in
                      loop (curFNext, hMod, d + 1, (g, d) :: acc)
                    end
                  else
                    loop (curF, hNext, d + 1, acc)
                end
            end
        in
          loop (makeMonic fctx p, xPoly, 1, [])
        end
    end

  fun factorCantor (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a poly, d : int) : 'a poly list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val p = normalize r p0
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorCantor", "factor degree must be >= 1")
      else if isZeroPoly p then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorCantor", "cannot factor zero polynomial")
      else if degree p = 0 then []
      else if degree p mod d <> 0 then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorCantor",
          "polynomial degree must be a multiple of d")
      else if degree p = d then [makeMonic fctx p]
      else
        let
          val fInit = makeMonic fctx p
          val pChar = #prime ffctx
          val qOrder = #order ffctx
          val nExt = #degree ffctx
          val gGen = #primRoot ffctx
          val gBasis = Vector.tabulate (nExt, fn i => RingCtx.pow r (gGen, IntInf.fromInt i))
          val onePoly = constPoly r (#one r)
          val prngMod : IntInf.int = IntInf.<< (oneI, 0w64)
          val prngMul : IntInf.int = IntInf.fromLarge 6364136223846793005
          val prngInc : IntInf.int = IntInf.fromLarge 1442695040888963407
          fun nextRand (s : IntInf.int) : IntInf.int =
            IntInf.mod (IntInf.+ (IntInf.* (s, prngMul), prngInc), prngMod)
          fun randWord64 (s0 : IntInf.int) : IntInf.int * IntInf.int =
            let
              val s1 = nextRand s0
              val s2 = nextRand s1
              val hi1 = IntInf.~>> (s1, 0w32)
              val hi2 = IntInf.~>> (s2, 0w32)
            in
              (IntInf.+ (IntInf.<< (hi1, 0w32), hi2), s2)
            end
          fun randFieldElem (s0 : IntInf.int) : 'a * IntInf.int =
            if nExt = 1 then
              let
                val (w, s1) = randWord64 s0
                val c = IntInf.mod (w, pChar)
              in
                (#fromInt r c, s1)
              end
            else
              let
                fun loop (i, s, acc) =
                  if i >= nExt then (acc, s)
                  else
                    let
                      val (w, s1) = randWord64 s
                      val c = #fromInt r (IntInf.mod (w, pChar))
                      val term = #mul r (c, Vector.sub (gBasis, i))
                    in
                      loop (i + 1, s1, #add r (acc, term))
                    end
              in
                loop (0, s0, #zero r)
              end
          fun randNonzeroElem (s0 : IntInf.int) : 'a * IntInf.int =
            let
              fun draw s =
                let
                  val (c, s1) = randFieldElem s
                in
                  if #isZero r c then draw s1 else (c, s1)
                end
            in
              draw s0
            end
          fun randNonMonicPoly (degTarget : int, s0 : IntInf.int) : 'a poly * IntInf.int =
            let
              val (lc, s1) = randNonzeroElem s0
              fun build (i, s, acc) =
                if i >= degTarget then
                  (normalize r (Vector.fromList (List.rev (lc :: acc))), s)
                else
                  let
                    val (c, sNext) = randFieldElem s
                  in
                    build (i + 1, sNext, c :: acc)
                  end
            in
              build (0, s1, [])
            end
          val expOdd =
            if pChar = twoI then zeroI
            else
              let
                fun powInfExp (b, e) =
                  let
                    fun go (base, k, acc) =
                      if k = 0 then acc
                      else
                        let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
                          if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
                        end
                  in
                    go (b, e, oneI)
                  end
              in
                IntInf.quot (IntInf.- (powInfExp (qOrder, d), oneI), twoI)
              end
          fun splitChar2Trace (a : 'a poly, f : 'a poly) : 'a poly =
            let
              val totalSteps = nExt * d
              fun loop (k, cur, sumAcc) =
                if k >= totalSteps then sumAcc
                else
                  let
                    val sq = #2 (divRem fctx (mul r (cur, cur), f))
                  in
                    loop (k + 1, sq, add r (sumAcc, sq))
                  end
            in
              loop (1, a, a)
            end
          val maxIters = #maxIters MathBudget.default
          fun splitPoly (f : 'a poly, seed : IntInf.int, acc : 'a poly list) : 'a poly list * IntInf.int =
            let
              val df = degree f
            in
              if df = d then (f :: acc, seed)
              else
                let
                  fun tryLoop (iter, s) =
                    if iter > maxIters then
                      MathError.raiseError (MathError.Budget, "PolyCtx.factorCantor",
                        "exceeded Cantor-Zassenhaus iteration budget")
                    else
                      let
                        val (wDeg, s1) = randWord64 s
                        val degA = 1 + IntInf.toInt (IntInf.mod (wDeg, IntInf.fromInt (df - 1)))
                        val (a, s2) = randNonMonicPoly (degA, s1)
                        val g1 = gcd fctx (f, a)
                      in
                        if degree g1 > 0 andalso degree g1 < df then
                          let
                            val (f2, _) = divRem fctx (f, g1)
                            val (acc1, s3) = splitPoly (g1, s2, acc)
                          in
                            splitPoly (f2, s3, acc1)
                          end
                        else
                          let
                            val b =
                              if pChar = twoI then splitChar2Trace (a, f)
                              else sub r (powMod fctx (a, expOdd, f), onePoly)
                            val g2 = gcd fctx (f, b)
                          in
                            if degree g2 > 0 andalso degree g2 < df then
                              let
                                val (f2, _) = divRem fctx (f, g2)
                                val (acc1, s3) = splitPoly (g2, s2, acc)
                              in
                                splitPoly (f2, s3, acc1)
                              end
                            else
                              tryLoop (iter + 1, s2)
                          end
                      end
                in
                  tryLoop (0, seed)
                end
            end
          val (rawFactors, _) = splitPoly (fInit, IntInf.fromInt 123456789, [])
          fun sortPolys xs =
            let
              fun split [] = ([], [])
                | split [a] = ([a], [])
                | split (a :: b :: rest) =
                    let val (l, r0) = split rest in (a :: l, b :: r0) end
              fun merge ([], ys) = ys
                | merge (xs0, []) = xs0
                | merge (a :: as0, b :: bs0) =
                    case polyCompare r (a, b) of
                      GREATER => b :: merge (a :: as0, bs0)
                    | _ => a :: merge (as0, b :: bs0)
              fun msort [] = []
                | msort [a] = [a]
                | msort l =
                    let val (a, b) = split l in merge (msort a, msort b) end
            in
              msort xs
            end
        in
          sortPolys rawFactors
        end
    end

  fun factorFiniteField (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a poly) : 'a * ('a poly * int) list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val p = normalize r p0
    in
      if isZeroPoly p then
        MathError.raiseError (MathError.Domain, "PolyCtx.factorFiniteField",
          "cannot factor zero polynomial")
      else
        let
          val lc = leadAt r p
        in
          if degree p = 0 then (lc, [])
          else
            let
              val sqf = factorSqf ffctx (makeMonic fctx p)
              val allFactors =
                List.concat (List.map (fn (g, mult) =>
                  let
                    val ddf = factorDdf ffctx g
                  in
                    List.concat (List.map (fn (hdPoly, d) =>
                      List.map (fn irred => (irred, mult)) (factorCantor ffctx (hdPoly, d))) ddf)
                  end) sqf)
            in
              (lc, sortPolyPairs r allFactors)
            end
        end
    end

  fun isIrreducibleFiniteField (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a poly) : bool =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val p = normalize r p0
      val d = degree p
    in
      if d <= 0 then false
      else if d = 1 then true
      else
        let
          val f = makeMonic fctx p
          val q = #order ffctx
          val xPoly = normalize r (Vector.fromList [#zero r, #one r])
          val {factors = dPrimes, ...} = FactorInt.factorInt (IntInf.fromInt d)
          val checkExps =
            let
              val raw = List.map (fn (pr, _) => d div IntInf.toInt pr) dPrimes
              fun sortUniq [] = []
                | sortUniq (z :: zs) =
                    let
                      fun ins (v, []) = [v]
                        | ins (v, w :: ws) =
                            if v < w then v :: w :: ws
                            else if v = w then w :: ws
                            else w :: ins (v, ws)
                    in
                      ins (z, sortUniq zs)
                    end
            in
              sortUniq raw
            end
          fun stepTo (curStep, curH, targetStep) =
            if curStep >= targetStep then curH
            else stepTo (curStep + 1, powMod fctx (curH, q, f), targetStep)
          fun checkSubExps ([], curStep, curH) =
                let
                  val hFull = stepTo (curStep, curH, d)
                in
                  polyEqual r (hFull, xPoly)
                end
            | checkSubExps (m :: ms, curStep, curH) =
                let
                  val hM = stepTo (curStep, curH, m)
                  val g = gcd fctx (f, sub r (hM, xPoly))
                in
                  if degree g > 0 then false
                  else checkSubExps (ms, m, hM)
                end
        in
          checkSubExps (checkExps, 0, xPoly)
        end
    end

  fun rootsFiniteField (ffctx : 'a RingCtx.finite_field_ctx) (p0 : 'a poly) : ('a * int) list =
    let
      val fctx = #field ffctx
      val r = #ring fctx
      val p = normalize r p0
    in
      if isZeroPoly p then
        MathError.raiseError (MathError.Domain, "PolyCtx.rootsFiniteField",
          "zero polynomial has infinitely many roots")
      else if degree p = 0 then []
      else
        let
          val q = #order ffctx
          val xPoly = normalize r (Vector.fromList [#zero r, #one r])
          val sqf = factorSqf ffctx (makeMonic fctx p)
          val roots =
            List.concat (List.map (fn (g, mult) =>
              let
                val xq = powMod fctx (xPoly, q, g)
                val linProd = gcd fctx (g, sub r (xq, xPoly))
              in
                if degree linProd <= 0 then []
                else
                  let
                    val linFacs = factorCantor ffctx (linProd, 1)
                  in
                    List.map (fn lin => (#neg r (coeffAt r (lin, 0)), mult)) linFacs
                  end
              end) sqf)
          fun cmp ((a1, e1), (a2, e2)) =
            case #compare r (a1, a2) of
              EQUAL => Int.compare (e1, e2)
            | ord => ord
          fun split [] = ([], [])
            | split [a] = ([a], [])
            | split (a :: b :: rest) =
                let val (l, r0) = split rest in (a :: l, b :: r0) end
          fun merge ([], ys) = ys
            | merge (xs0, []) = xs0
            | merge (a :: as0, b :: bs0) =
                case cmp (a, b) of
                  GREATER => b :: merge (a :: as0, bs0)
                | _ => a :: merge (as0, b :: bs0)
          fun msort [] = []
            | msort [a] = [a]
            | msort l =
                let val (a, b) = split l in merge (msort a, msort b) end
        in
          msort roots
        end
    end

  fun makePrimeFieldCtx (p : IntInf.int) : IntInf.int RingCtx.finite_field_ctx =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "PolyCtx", "modulus is not prime")
    else
      let
        fun gcdExtInf (a, b) =
          let
            fun go (r0, r1, s0, s1) =
              if r1 = zeroI then (r0, s0)
              else
                let val (q, r2) = IntInf.quotRem (r0, r1) in
                  go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)))
                end
            val (g, s) = go (IntInf.abs a, IntInf.abs b, oneI, zeroI)
          in
            (g, if IntInf.< (a, zeroI) then IntInf.~ s else s)
          end
        fun invP a =
          let
            val a0 = IntInf.mod (a, p)
          in
            if a0 = zeroI then
              MathError.raiseError (MathError.DivByZero, "PrimeFieldCtx.inv", "division by zero")
            else
              let val (_, u) = gcdExtInf (a0, p) in IntInf.mod (u, p) end
          end
        val rCtx : IntInf.int RingCtx.ring_ctx = {
          name = "F_" ^ IntInf.toString p,
          isCommutative = true,
          characteristic = p,
          zero = zeroI,
          one = oneI,
          isZero = fn x => x = zeroI,
          equal = fn (a, b) => a = b,
          compare = IntInf.compare,
          toString = IntInf.toString,
          add = fn (a, b) =>
            let val s = IntInf.+ (a, b) in if IntInf.>= (s, p) then IntInf.- (s, p) else s end,
          sub = fn (a, b) =>
            let val d = IntInf.- (a, b) in if IntInf.< (d, zeroI) then IntInf.+ (d, p) else d end,
          neg = fn a => if a = zeroI then zeroI else IntInf.- (p, a),
          mul = fn (a, b) => IntInf.mod (IntInf.* (a, b), p),
          fromInt = fn n => IntInf.mod (n, p),
          invOpt = fn a => if a = zeroI then NONE else SOME (invP a)
        }
        val fCtx : IntInf.int RingCtx.field_ctx = {
          ring = rCtx,
          inv = invP,
          divF = fn (a, b) => IntInf.mod (IntInf.* (a, invP b), p),
          fromRational = fn q =>
            let
              val d = IntInf.mod (Rational.den q, p)
            in
              if d = zeroI then
                MathError.raiseError (MathError.DivByZero, "PrimeFieldCtx.fromRational",
                  "denominator vanishes mod p")
              else
                IntInf.mod (IntInf.* (Rational.num q, invP d), p)
            end
        }
      in
        {
          field = fCtx,
          prime = p,
          degree = 1,
          order = p,
          primRoot = oneI,
          frobenius = fn (a, _) => a
        }
      end

  fun factorModPrime (p : IntInf.int, poly : IntPoly.t) : IntInf.int * (IntPoly.t * int) list =
    let
      val ffctx = makePrimeFieldCtx p
      val r = #ring (#field ffctx)
      val pVec = normalize r (Vector.map (fn c => IntInf.mod (c, p)) (IntPoly.toCoeffs poly))
      val (lc, facs) = factorFiniteField ffctx pVec
    in
      (lc, List.map (fn (f, e) => (IntPoly.fromCoeffs f, e)) facs)
    end

  fun factorModCyclo (n : int, p : IntInf.int) : IntPoly.t list =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "PolyCtx.factorModCyclo", "n must be >= 1")
    else
      let
        val ffctx = makePrimeFieldCtx p
        val r = #ring (#field ffctx)
        val nInf = IntInf.fromInt n
      in
        if IntInf.rem (nInf, p) = zeroI then
          MathError.raiseError (MathError.Domain, "PolyCtx.factorModCyclo",
            "p must not divide n")
        else if n = 1 then
          [IntPoly.fromCoeffs (Vector.fromList [IntInf.mod (IntInf.fromInt (~1), p), oneI])]
        else
          let
            val divs = FactorInt.divisors nInf
            fun xPowMinus1 d =
              IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
                if i = 0 then IntInf.fromInt (~1)
                else if i = d then oneI
                else zeroI))
            val (num, den) =
              Vector.foldl (fn (dInf, (nAcc, dAcc)) =>
                let
                  val mu = ArithFn.moebius (IntInf.quot (nInf, dInf))
                  val d = IntInf.toInt dInf
                in
                  if mu = 1 then (IntPoly.mul (nAcc, xPowMinus1 d), dAcc)
                  else if mu = ~1 then (nAcc, IntPoly.mul (dAcc, xPowMinus1 d))
                  else (nAcc, dAcc)
                end) (IntPoly.one, IntPoly.one) divs
            val phiZ = Option.valOf (IntPoly.exactDiv (num, den))
            val phiP = normalize r (Vector.map (fn c => IntInf.mod (c, p)) (IntPoly.toCoeffs phiZ))
            val pModN = IntInf.mod (p, nInf)
            fun multOrder (cur, k) =
              if cur = oneI then k
              else multOrder (IntInf.mod (IntInf.* (cur, pModN), nInf), k + 1)
            val ordP = multOrder (pModN, 1)
            val facs = factorCantor ffctx (phiP, ordP)
          in
            List.map IntPoly.fromCoeffs facs
          end
      end

  fun rootsModPrime (p : IntInf.int, poly : IntPoly.t) : IntInf.int list =
    let
      val ffctx = makePrimeFieldCtx p
      val r = #ring (#field ffctx)
      val pVec = normalize r (Vector.map (fn c => IntInf.mod (c, p)) (IntPoly.toCoeffs poly))
      val roots = rootsFiniteField ffctx pVec
    in
      List.map #1 roots
    end
end

(* PolyFn: static functor building univariate polynomials over any compile-time `RING`.

   Implements: POLY where type coeff = R.t *)
functor PolyFn (structure R : RING) :> POLY where type coeff = R.t =
struct
  type coeff = R.t
  type t = coeff vector

  val zero : t = Vector.fromList []

  fun trim (v : coeff vector) : t =
    let
      fun findTop i =
        if i < 0 then ~1
        else if R.isZero (Vector.sub (v, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then zero
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  val one : t = trim (Vector.fromList [R.one])
  val x : t = trim (Vector.fromList [R.zero, R.one])

  fun const (c : coeff) : t =
    if R.isZero c then zero else Vector.fromList [c]

  fun fromCoeffs (cs : coeff vector) : t = trim cs

  fun toCoeffs (p : t) : coeff vector = p

  fun degree (p : t) : int = Vector.length p - 1

  fun lead (p : t) : coeff =
    let
      val n = Vector.length p
    in
      if n = 0 then R.zero else Vector.sub (p, n - 1)
    end

  fun coeff (p : t, k : int) : coeff =
    if k < 0 orelse k >= Vector.length p then R.zero else Vector.sub (p, k)

  fun add (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 then b
      else if nb = 0 then a
      else
        trim (Vector.tabulate (Int.max (na, nb), fn i =>
          R.add (coeff (a, i), coeff (b, i))))
    end

  fun sub (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if nb = 0 then a
      else if na = 0 then Vector.map R.neg b
      else
        trim (Vector.tabulate (Int.max (na, nb), fn i =>
          R.sub (coeff (a, i), coeff (b, i))))
    end

  fun neg (a : t) : t = Vector.map R.neg a

  fun mul (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then zero
      else
        let
          val len = na + nb - 1
          val arr = Array.array (len, R.zero)
          fun outer i =
            if i >= na then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= nb then ()
                  else
                    let
                      val idx = i + j
                      val cur = Array.sub (arr, idx)
                    in
                      Array.update (arr, idx, R.add (cur, R.mul (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if R.isZero ai then outer (i + 1)
                else (inner 0; outer (i + 1))
              end
          val () = outer 0
        in
          trim (Array.vector arr)
        end
    end

  fun pow (a : t, n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "PolyFn.pow", "negative exponent")
    else if n = 0 then one
    else if Vector.length a = 0 then zero
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let
              val acc' = if k mod 2 = 1 then mul (acc, base) else acc
            in
              if k = 1 then acc' else go (mul (base, base), k div 2, acc')
            end
      in
        go (a, n, one)
      end

  fun deriv (p : t) : t =
    let
      val n = Vector.length p
    in
      if n <= 1 then zero
      else
        trim (Vector.tabulate (n - 1, fn i =>
          R.mul (R.fromInt (IntInf.fromInt (i + 1)), Vector.sub (p, i + 1))))
    end

  fun eval (p : t, v : coeff) : coeff =
    let
      val n = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, R.add (Vector.sub (p, i), R.mul (acc, v)))
    in
      go (n - 1, R.zero)
    end

  fun subst (p : t, q : t) : t =
    let
      val n = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, add (mul (acc, q), const (Vector.sub (p, i))))
    in
      go (n - 1, zero)
    end
end
