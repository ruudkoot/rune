(* Dense univariate polynomials over `Q` (`Rational.t`) forming a Euclidean
   domain with denominator-clearing `IntPoly` delegation, recursive half-GCD,
   Lagrange/Newton interpolation, and formal integration and summation.

   Implements: RAT_POLY *)

structure RatPoly :> RAT_POLY =
struct
  type t = Rational.t vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  val zero : t = Vector.fromList []
  val one : t = Vector.fromList [Rational.one]
  val x : t = Vector.fromList [Rational.zero, Rational.one]

  (* ---- Internal helpers ---- *)

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else Rational.lcm (a, b)

  fun trim (v : Rational.t vector) : t =
    let
      fun findTop i =
        if i < 0 then ~1
        else if Rational.isZero (Vector.sub (v, i)) then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then zero
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun trimArray (arr : Rational.t array, len : int) : t =
    let
      fun findTop i =
        if i < 0 then ~1
        else if Rational.isZero (Array.sub (arr, i)) then findTop (i - 1)
        else i
      val top = findTop (len - 1)
    in
      if top < 0 then zero
      else Vector.tabulate (top + 1, fn i => Array.sub (arr, i))
    end

  fun powRat (r : Rational.t, e : int) : Rational.t = Rational.pow (r, e)

  (* ---- Construction and inspection ---- *)

  fun const (c : Rational.t) : t =
    if Rational.isZero c then zero else Vector.fromList [c]

  fun fromCoeffs (cs : Rational.t vector) : t = trim cs

  fun fromIntPoly (p : IntPoly.t) : t =
    Vector.map Rational.fromIntInf (IntPoly.toCoeffs p)

  fun toCoeffs (p : t) : Rational.t vector = p

  fun clearDenom (p : t) : IntPoly.t * IntInf.int =
    if Vector.length p = 0 then (IntPoly.zero, oneI)
    else
      let
        val denLcm = Vector.foldl (fn (q, acc) => lcmInf (Rational.den q, acc)) oneI p
        val intCoeffs =
          Vector.map (fn q =>
            IntInf.* (Rational.num q, IntInf.quot (denLcm, Rational.den q))) p
      in
        (IntPoly.fromCoeffs intCoeffs, denLcm)
      end

  fun isZero (p : t) : bool = Vector.length p = 0

  fun degree (p : t) : int = Vector.length p - 1

  fun lead (p : t) : Rational.t =
    let
      val n = Vector.length p
    in
      if n = 0 then Rational.zero else Vector.sub (p, n - 1)
    end

  fun coeff (p : t, k : int) : Rational.t =
    if k < 0 orelse k >= Vector.length p then Rational.zero else Vector.sub (p, k)

  fun makeMonic (p : t) : t =
    if isZero p then zero
    else
      let
        val lc = lead p
      in
        if lc = Rational.one then p
        else Vector.map (fn c => Rational./ (c, lc)) p
      end

  (* ---- Arithmetic ---- *)

  fun add (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 then b
      else if nb = 0 then a
      else
        let
          val n = Int.max (na, nb)
        in
          trim (Vector.tabulate (n, fn i => Rational.+ (coeff (a, i), coeff (b, i))))
        end
    end

  fun sub (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if nb = 0 then a
      else if na = 0 then Vector.map Rational.~ b
      else
        let
          val n = Int.max (na, nb)
        in
          trim (Vector.tabulate (n, fn i => Rational.- (coeff (a, i), coeff (b, i))))
        end
    end

  fun neg (a : t) : t = Vector.map Rational.~ a

  fun scale (c : Rational.t, a : t) : t =
    if Rational.isZero c orelse isZero a then zero
    else if c = Rational.one then a
    else Vector.map (fn ci => Rational.* (c, ci)) a

  fun mul (a : t, b : t) : t =
    if isZero a orelse isZero b then zero
    else if Vector.length a = 1 then scale (Vector.sub (a, 0), b)
    else if Vector.length b = 1 then scale (Vector.sub (b, 0), a)
    else
      let
        val (ia, da) = clearDenom a
        val (ib, db) = clearDenom b
        val prod = IntPoly.mul (ia, ib)
        val denom = Rational.fromIntInf (IntInf.* (da, db))
      in
        Vector.map (fn c => Rational./ (Rational.fromIntInf c, denom)) (IntPoly.toCoeffs prod)
      end

  fun pow (a : t, n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "RatPoly.pow", "negative exponent in Q[x]")
    else if n = 0 then one
    else if isZero a then zero
    else
      let
        val degA = degree a
        val () =
          if degA > 0 then
            let
              val maxDeg = #maxDegree MathBudget.default
              val prodDeg = IntInf.* (IntInf.fromInt n, IntInf.fromInt degA)
            in
              if IntInf.> (prodDeg, IntInf.fromInt maxDeg) then
                MathError.raiseError (MathError.Budget, "RatPoly.pow",
                  "polynomial degree " ^ IntInf.toString prodDeg ^ " exceeds budget maxDegree")
              else ()
            end
          else ()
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

  fun divRem (a : t, b : t) : t * t =
    if isZero b then
      MathError.raiseError (MathError.DivByZero, "RatPoly.divRem", "polynomial division by zero")
    else
      let
        val da = degree a
        val db = degree b
      in
        if da < db then (zero, a)
        else if db = 0 then (scale (Rational.inv (lead b), a), zero)
        else
          let
            val lcb = lead b
            val rArr = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
            val qLen = da - db + 1
            val qArr = Array.array (qLen, Rational.zero)
            fun step k =
              if k < db then ()
              else
                let
                  val ck = Array.sub (rArr, k)
                in
                  if Rational.isZero ck then step (k - 1)
                  else
                    let
                      val qk = Rational./ (ck, lcb)
                      val sh = k - db
                      val () = Array.update (qArr, sh, qk)
                      fun subLoop j =
                        if j > db then ()
                        else
                          let
                            val idx = sh + j
                          in
                            Array.update (rArr, idx,
                              Rational.- (Array.sub (rArr, idx), Rational.* (qk, Vector.sub (b, j))));
                            subLoop (j + 1)
                          end
                    in
                      subLoop 0;
                      step (k - 1)
                    end
                end
            val () = step da
          in
            (trimArray (qArr, qLen), trimArray (rArr, db))
          end
      end

  fun gcd (a : t, b : t) : t =
    if isZero a then makeMonic b
    else if isZero b then makeMonic a
    else
      let
        val (ia, _) = clearDenom a
        val (ib, _) = clearDenom b
        val ig = IntPoly.gcd (ia, ib)
      in
        makeMonic (fromIntPoly ig)
      end

  fun gcdExt (a : t, b : t) : {g : t, u : t, v : t} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if isZero r1 then
          if isZero r0 then {g = zero, u = zero, v = zero}
          else
            let
              val invLc = Rational.inv (lead r0)
            in
              {g = scale (invLc, r0), u = scale (invLc, s0), v = scale (invLc, t0)}
            end
        else
          let
            val (q, r2) = divRem (r0, r1)
            val s2 = sub (s0, mul (q, s1))
            val t2 = sub (t0, mul (q, t1))
          in
            go (r1, r2, s1, s2, t1, t2)
          end
    in
      go (a, b, one, zero, zero, one)
    end

  (* ---- Recursive half-GCD in Q[x] via shared-denominator IntPoly ---- *)

  type ip_rat = IntPoly.t * IntInf.int
  type ip_mat = IntPoly.t * IntPoly.t * IntPoly.t * IntPoly.t * IntInf.int

  fun ipIsZero ((p, _) : ip_rat) : bool = IntPoly.isZero p
  fun ipDegree ((p, _) : ip_rat) : int = IntPoly.degree p

  fun gcdPolyWith (p : IntPoly.t, g0 : IntInf.int) : IntInf.int =
    if g0 = oneI orelse IntPoly.isZero p then g0
    else
      let
        val cs = IntPoly.toCoeffs p
        val n = Vector.length cs
        val g1 = Rational.gcd (g0, Vector.sub (cs, n - 1))
        fun loop (i, g) =
          if g = oneI orelse i >= n - 1 then g
          else loop (i + 1, Rational.gcd (g, Vector.sub (cs, i)))
      in
        loop (0, g1)
      end

  fun ipNormalize (p : IntPoly.t, dp : IntInf.int) : ip_rat =
    if IntPoly.isZero p then (IntPoly.zero, oneI)
    else
      let
        val (pPos, dpPos) =
          if IntInf.< (dp, zeroI) then (IntPoly.neg p, IntInf.~ dp) else (p, dp)
        val g = gcdPolyWith (pPos, dpPos)
      in
        if g = oneI then (pPos, dpPos)
        else
          let
            val cs = IntPoly.toCoeffs pPos
            val p' = IntPoly.fromCoeffs (Vector.map (fn c => IntInf.quot (c, g)) cs)
          in
            (p', IntInf.quot (dpPos, g))
          end
      end

  fun ipMatNorm (m00 : IntPoly.t, m01 : IntPoly.t, m10 : IntPoly.t, m11 : IntPoly.t, d : IntInf.int) : ip_mat =
    let
      val (s, dPos) = if IntInf.< (d, zeroI) then (IntInf.fromInt ~1, IntInf.~ d) else (oneI, d)
      val g = gcdPolyWith (m11, gcdPolyWith (m10, gcdPolyWith (m01, gcdPolyWith (m00, dPos))))
    in
      if g = oneI andalso s = oneI then (m00, m01, m10, m11, dPos)
      else
        let
          val divF = IntInf.* (s, g)
          fun sc p =
            if IntPoly.isZero p then p
            else IntPoly.fromCoeffs (Vector.map (fn c => IntInf.quot (c, divF)) (IntPoly.toCoeffs p))
        in
          (sc m00, sc m01, sc m10, sc m11, IntInf.quot (dPos, g))
        end
    end

  fun ipNeg ((p, dp) : ip_rat) : ip_rat = (IntPoly.neg p, dp)

  fun ipAdd ((a, da) : ip_rat, (b, db) : ip_rat) : ip_rat =
    if IntPoly.isZero a then (b, db)
    else if IntPoly.isZero b then (a, da)
    else if da = db then ipNormalize (IntPoly.add (a, b), da)
    else
      let
        val g = Rational.gcd (da, db)
        val da' = IntInf.quot (da, g)
        val db' = IntInf.quot (db, g)
      in
        ipNormalize (IntPoly.add (IntPoly.scale (db', a), IntPoly.scale (da', b)),
                     IntInf.* (da', db))
      end

  fun ipSub ((a, da) : ip_rat, (b, db) : ip_rat) : ip_rat =
    ipAdd ((a, da), ipNeg (b, db))

  fun ipSliceHi ((p, dp) : ip_rat, s : int) : ip_rat =
    let
      val cs = IntPoly.toCoeffs p
      val n = Vector.length cs
    in
      if s <= 0 then (p, dp)
      else if s >= n then (IntPoly.zero, oneI)
      else (IntPoly.fromCoeffs (Vector.tabulate (n - s, fn i => Vector.sub (cs, i + s))), dp)
    end

  fun ipDivRem ((a, da) : ip_rat, (b, db) : ip_rat) : ip_rat * ip_rat =
    let
      val degA = IntPoly.degree a
      val degB = IntPoly.degree b
    in
      if degA < degB then ((IntPoly.zero, oneI), (a, da))
      else if degA - degB <= 4 then
        let
          val (qInt, rInt) = IntPoly.pseudoDivRem (a, b)
          val lcb = IntPoly.lead b
          val steps = degA - degB + 1
          val mult = IntInf.pow (lcb, steps)
          val qRat = ipNormalize (IntPoly.scale (db, qInt), IntInf.* (da, mult))
          val rRat = ipNormalize (rInt, IntInf.* (da, mult))
        in
          (qRat, rRat)
        end
      else
        let
          val lcb = IntPoly.lead b
          val qArr = Array.array (degA - degB + 1, Rational.zero)
          fun step (cur : ip_rat) =
            let
              val (cp, cdp) = cur
              val dc = IntPoly.degree cp
            in
              if dc < degB then cur
              else
                let
                  val sh = dc - degB
                  val lc = IntPoly.lead cp
                  val qk = Rational.make (IntInf.* (lc, db), IntInf.* (cdp, lcb))
                  val () = Array.update (qArr, sh, qk)
                  val bShifted =
                    IntPoly.fromCoeffs (Vector.tabulate (dc + 1, fn i =>
                      if i < sh then zeroI else IntPoly.coeff (b, i - sh)))
                  val subTerm = (IntPoly.scale (Rational.num qk, bShifted), IntInf.* (Rational.den qk, db))
                in
                  step (ipSub (cur, subTerm))
                end
            end
          val rem = step (a, da)
          val qPoly = trimArray (qArr, degA - degB + 1)
        in
          (clearDenom qPoly, rem)
        end
    end

  fun ipMatMul ((a00, a01, a10, a11, da) : ip_mat, (b00, b01, b10, b11, db) : ip_mat) : ip_mat =
    ipMatNorm (
      IntPoly.add (IntPoly.mul (a00, b00), IntPoly.mul (a01, b10)),
      IntPoly.add (IntPoly.mul (a00, b01), IntPoly.mul (a01, b11)),
      IntPoly.add (IntPoly.mul (a10, b00), IntPoly.mul (a11, b10)),
      IntPoly.add (IntPoly.mul (a10, b01), IntPoly.mul (a11, b11)),
      IntInf.* (da, db))

  (* Apply [[0, 1], [1, -q/dq]] * (M / dm) using only 2 IntPoly multiplications *)
  fun ipStepMat ((q, dq) : ip_rat, (m00, m01, m10, m11, dm) : ip_mat) : ip_mat =
    ipMatNorm (
      IntPoly.scale (dq, m10),
      IntPoly.scale (dq, m11),
      IntPoly.sub (IntPoly.scale (dq, m00), IntPoly.mul (q, m10)),
      IntPoly.sub (IntPoly.scale (dq, m01), IntPoly.mul (q, m11)),
      IntInf.* (dq, dm))

  fun ipMatApply ((m00, m01, m10, m11, dm) : ip_mat, (pa, da) : ip_rat, (pb, db) : ip_rat)
        : ip_rat * ip_rat =
    let
      val g = Rational.gcd (da, db)
      val da' = IntInf.quot (da, g)
      val db' = IntInf.quot (db, g)
      val paS = IntPoly.scale (db', pa)
      val pbS = IntPoly.scale (da', pb)
      val dOut = IntInf.* (dm, IntInf.* (da', db))
    in
      (ipNormalize (IntPoly.add (IntPoly.mul (m00, paS), IntPoly.mul (m01, pbS)), dOut),
       ipNormalize (IntPoly.add (IntPoly.mul (m10, paS), IntPoly.mul (m11, pbS)), dOut))
    end

  (* Compute unimodular M such that M * [a, b]^T = [a', b']^T with
     deg b' < (deg a + 1) div 2 <= deg a', assuming deg a > deg b. *)
  fun halfGcdHalf (a : ip_rat, b : ip_rat) : ip_mat =
    let
      val idMat : ip_mat = (IntPoly.one, IntPoly.zero, IntPoly.zero, IntPoly.one, oneI)
      val da = ipDegree a
      val db = ipDegree b
      val threshold = (da + 1) div 2
    in
      if db < threshold orelse ipIsZero b then idMat
      else if da < 24 then
        let
          fun loop (r0, r1, m) =
            if ipIsZero r1 orelse ipDegree r1 < threshold then m
            else
              let
                val (q, r2) = ipDivRem (r0, r1)
              in
                loop (r1, r2, ipStepMat (q, m))
              end
        in
          loop (a, b, idMat)
        end
      else
        let
          val mShift = da div 2
          val a1 = ipSliceHi (a, mShift)
          val b1 = ipSliceHi (b, mShift)
          val rMat = halfGcdHalf (a1, b1)
          val (c, d) = ipMatApply (rMat, a, b)
        in
          if ipIsZero d orelse ipDegree d < threshold then rMat
          else
            let
              val (q, e) = ipDivRem (c, d)
              val m1 = ipStepMat (q, rMat)
            in
              if ipIsZero e orelse ipDegree e < threshold then m1
              else
                let
                  val sShift = 2 * threshold - 1 - ipDegree d
                  val m2 =
                    if sShift < 0 orelse ipDegree d - sShift >= da - 1 then
                      idMat
                    else
                      halfGcdHalf (ipSliceHi (d, sShift), ipSliceHi (e, sShift))
                  val mCombined = ipMatMul (m2, m1)
                  val (aFin, bFin) = ipMatApply (mCombined, a, b)
                  fun finish (r0, r1, mat) =
                    if ipIsZero r1 orelse ipDegree r1 < threshold then mat
                    else
                      let
                        val (qf, r2) = ipDivRem (r0, r1)
                      in
                        finish (r1, r2, ipStepMat (qf, mat))
                      end
                in
                  finish (aFin, bFin, mCombined)
                end
            end
        end
    end

  (* Compute unimodular M reducing (a, b) with deg a > deg b to deg b' < threshold,
     where (deg a + 1) div 2 <= threshold <= deg a. *)
  fun halfGcdBelow (a : ip_rat, b : ip_rat, threshold : int) : ip_mat =
    let
      val idMat : ip_mat = (IntPoly.one, IntPoly.zero, IntPoly.zero, IntPoly.one, oneI)
      val da = ipDegree a
      val db = ipDegree b
    in
      if db < threshold orelse ipIsZero b then idMat
      else if threshold <= (da + 1) div 2 then
        halfGcdHalf (a, b)
      else
        let
          val mShift = 2 * threshold - da
          val rMat =
            if mShift <= 0 then halfGcdHalf (a, b)
            else halfGcdHalf (ipSliceHi (a, mShift), ipSliceHi (b, mShift))
          val (aFin, bFin) = ipMatApply (rMat, a, b)
          fun finish (r0, r1, mat) =
            if ipIsZero r1 orelse ipDegree r1 < threshold then mat
            else
              let
                val (qf, r2) = ipDivRem (r0, r1)
              in
                finish (r1, r2, ipStepMat (qf, mat))
              end
        in
          finish (aFin, bFin, rMat)
        end
    end

  fun ipToRat ((p, dp) : ip_rat) : t =
    if IntPoly.isZero p then zero
    else
      let
        val denom = Rational.fromIntInf dp
      in
        Vector.map (fn c => Rational./ (Rational.fromIntInf c, denom)) (IntPoly.toCoeffs p)
      end

  fun halfGcd (a : t, b : t) : {m00 : t, m01 : t, m10 : t, m11 : t, a : t, b : t} =
    let
      val da = degree a
      val db = degree b
      val maxD = Int.max (da, db)
    in
      if da < 0 orelse db < 0 then
        {m00 = one, m01 = zero, m10 = zero, m11 = one, a = a, b = b}
      else if da = 0 andalso db = 0 then
        let
          val q = Rational./ (lead a, lead b)
        in
          {m00 = zero, m01 = one, m10 = one, m11 = neg (const q), a = b, b = zero}
        end
      else
        let
          val threshold = (maxD + 1) div 2
          val ia = clearDenom a
          val ib = clearDenom b
          val mat =
            if da > db then
              halfGcdHalf (ia, ib)
            else
              let
                val (q, r) = ipDivRem (ib, ia)
                val (qp, qd) = q
                val stepM : ip_mat = (IntPoly.scale (qd, IntPoly.one), IntPoly.zero, IntPoly.neg qp, IntPoly.scale (qd, IntPoly.one), qd)
              in
                if ipIsZero r orelse ipDegree r < threshold then stepM
                else
                  let
                    val mRest = halfGcdBelow (ia, r, threshold)
                  in
                    ipMatMul (mRest, stepM)
                  end
              end
          val (aOut, bOut) = ipMatApply (mat, ia, ib)
          val (m00, m01, m10, m11, dm) = mat
        in
          {m00 = ipToRat (m00, dm),
           m01 = ipToRat (m01, dm),
           m10 = ipToRat (m10, dm),
           m11 = ipToRat (m11, dm),
           a = ipToRat aOut,
           b = ipToRat bOut}
        end
    end

  fun lcm (a : t, b : t) : t =
    if isZero a orelse isZero b then zero
    else
      let
        val g = gcd (a, b)
        val (q, _) = divRem (a, g)
      in
        makeMonic (mul (q, b))
      end

  fun resultant (a : t, b : t) : Rational.t =
    let
      val da = degree a
      val db = degree b
    in
      if da < 0 orelse db < 0 then Rational.zero
      else if da = 0 andalso db = 0 then Rational.one
      else if da = 0 then powRat (lead a, db)
      else if db = 0 then powRat (lead b, da)
      else
        let
          val (ia, daDen) = clearDenom a
          val (ib, dbDen) = clearDenom b
          val iRes = IntPoly.resultant (ia, ib)
          val denom = IntInf.* (IntInf.pow (daDen, db), IntInf.pow (dbDen, da))
        in
          Rational.make (iRes, denom)
        end
    end

  (* ---- Calculus, interpolation, evaluation ---- *)

  fun deriv (p : t) : t =
    let
      val n = Vector.length p
    in
      if n <= 1 then zero
      else trim (Vector.tabulate (n - 1, fn i =>
        Rational.* (Rational.fromInt (i + 1), Vector.sub (p, i + 1))))
    end

  fun derivN (p : t, k : int) : t =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "RatPoly.derivN", "negative derivative order")
    else if k = 0 then p
    else if k > degree p then zero
    else
      let
        fun loop (cur, rem) = if rem = 0 then cur else loop (deriv cur, rem - 1)
      in
        loop (p, k)
      end

  fun disc (p : t) : Rational.t =
    let
      val d = degree p
    in
      if d <= 0 then Rational.zero
      else if d = 1 then Rational.one
      else
        let
          val (ip, dp) = clearDenom p
          val iDisc = IntPoly.disc ip
          val denom = IntInf.pow (dp, 2 * d - 2)
        in
          Rational.make (iDisc, denom)
        end
    end

  fun intFormal (p : t) : t =
    if isZero p then zero
    else
      let
        val n = Vector.length p
      in
        trim (Vector.tabulate (n + 1, fn i =>
          if i = 0 then Rational.zero
          else Rational./ (Vector.sub (p, i - 1), Rational.fromInt i)))
      end

  fun sumFormal (p : t) : t =
    if isZero p then zero
    else
      let
        val d = degree p
        val arr = Array.array (d + 2, Rational.zero)
        fun bernPlus j =
          if j = 1 then Rational.make (oneI, IntInf.fromInt 2)
          else Comb.bernFrac j
        fun addPower (k : int, ck : Rational.t) : unit =
          if Rational.isZero ck then ()
          else
            let
              val kp1 = k + 1
              val kp1Inf = IntInf.fromInt kp1
              val scaleFac = Rational./ (ck, Rational.fromInt kp1)
              fun loop j =
                if j > k then ()
                else
                  let
                    val b = bernPlus j
                  in
                    if Rational.isZero b then loop (j + 1)
                    else
                      let
                        val bin = Rational.fromIntInf (Comb.binomial (kp1Inf, j))
                        val term = Rational.* (scaleFac, Rational.* (bin, b))
                        val degOut = kp1 - j
                      in
                        Array.update (arr, degOut, Rational.+ (Array.sub (arr, degOut), term));
                        loop (j + 1)
                      end
                  end
            in
              loop 0
            end
        fun outer k =
          if k > d then ()
          else (addPower (k, Vector.sub (p, k)); outer (k + 1))
        val () = outer 0
      in
        trimArray (arr, d + 2)
      end

  fun eval (p : t, v : Rational.t) : Rational.t =
    let
      val n = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, Rational.+ (Rational.* (acc, v), Vector.sub (p, i)))
    in
      go (n - 1, Rational.zero)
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

  fun interpolate (xs : Rational.t vector, ys : Rational.t vector) : t =
    let
      val n = Vector.length xs
    in
      if n <> Vector.length ys then
        MathError.raiseError (MathError.Domain, "RatPoly.interpolate",
          "xs and ys vectors must have the same length")
      else if n = 0 then zero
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
                      val dx = Rational.- (Vector.sub (xs, i), Vector.sub (xs, i - j))
                    in
                      if Rational.isZero dx then
                        MathError.raiseError (MathError.Domain, "RatPoly.interpolate",
                          "duplicate abscissa in interpolation nodes")
                      else
                        let
                          val num = Rational.- (Array.sub (dd, i), Array.sub (dd, i - 1))
                        in
                          Array.update (dd, i, Rational./ (num, dx));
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
                val lin = fromCoeffs (Vector.fromList [Rational.~ (Vector.sub (xs, k)), Rational.one])
              in
                build (k - 1, add (mul (acc, lin), const (Array.sub (dd, k))))
              end
        in
          build (n - 2, const (Array.sub (dd, n - 1)))
        end
    end

  fun fromRoots (rs : Rational.t list) : t =
    let
      val vec = Vector.fromList rs
      fun prodTree (lo, hi) =
        if hi <= lo then one
        else if hi - lo = 1 then
          fromCoeffs (Vector.fromList [Rational.~ (Vector.sub (vec, lo)), Rational.one])
        else
          let
            val mid = lo + (hi - lo) div 2
          in
            mul (prodTree (lo, mid), prodTree (mid, hi))
          end
    in
      prodTree (0, Vector.length vec)
    end

  fun toString (varName : string, p : t) : string =
    let
      val v = if String.size varName = 0 then "x" else varName
      val d = degree p
    in
      if d < 0 then "0"
      else
        let
          fun fmtTerm (k : int, c : Rational.t, isFirst : bool) : string =
            let
              val negSign = Rational.sign c < 0
              val absC = Rational.abs c
              val prefix =
                if isFirst then (if negSign then "-" else "")
                else (if negSign then " - " else " + ")
              val body =
                if k = 0 then Rational.toString absC
                else
                  let
                    val xp = if k = 1 then v else v ^ "^" ^ Int.toString k
                  in
                    if absC = Rational.one then xp else Rational.toString absC ^ "*" ^ xp
                  end
            in
              prefix ^ body
            end
          fun go (k, isFirst, acc) =
            if k < 0 then String.concat (List.rev acc)
            else
              let
                val ck = Vector.sub (p, k)
              in
                if Rational.isZero ck then go (k - 1, isFirst, acc)
                else go (k - 1, false, fmtTerm (k, ck, isFirst) :: acc)
              end
        in
          go (d, true, [])
        end
    end

  val ringCtx : t RingCtx.ring_ctx = {
    name = "Q[x]",
    isCommutative = true,
    characteristic = zeroI,
    zero = zero,
    one = one,
    isZero = isZero,
    equal = fn (a, b) => (a = b),
    compare = fn (a, b) =>
      case Int.compare (degree a, degree b) of
        EQUAL =>
          let
            fun go i =
              if i < 0 then EQUAL
              else
                case Rational.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i - 1)
                | ord => ord
          in
            go (degree a)
          end
      | ord => ord,
    toString = fn p => toString ("x", p),
    add = add,
    sub = sub,
    neg = neg,
    mul = mul,
    fromInt = fn n => const (Rational.fromIntInf n),
    invOpt = fn p =>
      if degree p = 0 then SOME (const (Rational.inv (lead p)))
      else NONE
  }

  val euclideanCtx : t RingCtx.euclidean_ctx = {
    ring = ringCtx,
    exactDiv = fn (a, b) =>
      if isZero b then NONE
      else
        let
          val (q, r) = divRem (a, b)
        in
          if isZero r then SOME q else NONE
        end,
    unitNormal = fn p =>
      if isZero p then {unitPart = one, canonical = zero}
      else {unitPart = const (lead p), canonical = makeMonic p},
    divRem = divRem,
    gcd = gcd,
    gcdExt = gcdExt
  }
end
