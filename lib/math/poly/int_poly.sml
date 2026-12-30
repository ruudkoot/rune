(* Dense univariate polynomials over `Z` (`IntInf.int`) with schoolbook/
   Karatsuba/Kronecker multiplication, subresultant/modular GCD, modular CRT
   resultants and discriminants, quadratic Hensel lifting, and symbolic calculus.

   Implements: INT_POLY *)

structure IntPoly :> INT_POLY =
struct
  type t = IntInf.int vector

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  val zero : t = Vector.fromList []
  val one : t = Vector.fromList [oneI]
  val x : t = Vector.fromList [zeroI, oneI]

  (* ---- Internal helpers ---- *)

  fun intInfToAscii (n : IntInf.int) : string =
    if IntInf.< (n, zeroI) then "-" ^ IntInf.toString (IntInf.~ n)
    else IntInf.toString n

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x0, y0) = if y0 = zeroI then x0 else go (y0, IntInf.rem (x0, y0))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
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
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.abs (IntInf.* (IntInf.quot (a, gcdInf (a, b)), b))

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun invModOpt (a : IntInf.int, m : IntInf.int) : IntInf.int option =
    let
      val a0 = IntInf.mod (a, m)
      val {g, u, ...} = extGcdInf (a0, m)
    in
      if g = oneI then SOME (IntInf.mod (u, m)) else NONE
    end

  fun bitLengthInf (n : IntInf.int) : int =
    let
      val mask30 = IntInf.- (IntInf.<< (oneI, 0w30), oneI)
      fun small (0, acc) = acc
        | small (w, acc) = small (w div 2, acc + 1)
      fun go (y, acc) =
        if IntInf.<= (y, mask30) then acc + small (IntInf.toInt y, 0)
        else go (IntInf.~>> (y, 0w30), acc + 30)
    in
      if n = zeroI then 0 else go (IntInf.abs n, 0)
    end

  fun trim (v : IntInf.int vector) : t =
    let
      fun findTop i =
        if i < 0 then ~1
        else if Vector.sub (v, i) = zeroI then findTop (i - 1)
        else i
      val top = findTop (Vector.length v - 1)
    in
      if top < 0 then zero
      else if top = Vector.length v - 1 then v
      else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
    end

  fun trimArray (arr : IntInf.int array, len : int) : t =
    let
      fun findTop i =
        if i < 0 then ~1
        else if Array.sub (arr, i) = zeroI then findTop (i - 1)
        else i
      val top = findTop (len - 1)
    in
      if top < 0 then zero
      else Vector.tabulate (top + 1, fn i => Array.sub (arr, i))
    end

  (* ---- Construction and inspection ---- *)

  fun const (c : IntInf.int) : t =
    if c = zeroI then zero else Vector.fromList [c]

  fun fromCoeffs (cs : IntInf.int vector) : t = trim cs

  fun fromDescCoeffs (cs : IntInf.int list) : t =
    trim (Vector.fromList (List.rev cs))

  fun toCoeffs (p : t) : IntInf.int vector = p

  fun isZero (p : t) : bool = Vector.length p = 0

  fun degree (p : t) : int = Vector.length p - 1

  fun lead (p : t) : IntInf.int =
    let
      val n = Vector.length p
    in
      if n = 0 then zeroI else Vector.sub (p, n - 1)
    end

  fun coeff (p : t, k : int) : IntInf.int =
    if k < 0 orelse k >= Vector.length p then zeroI else Vector.sub (p, k)

  fun content (p : t) : IntInf.int =
    Vector.foldl (fn (c, g) => gcdInf (c, g)) zeroI p

  fun primitivePart (p : t) : t =
    if isZero p then zero
    else
      let
        val g = content p
        val s = if IntInf.< (lead p, zeroI) then IntInf.~ g else g
      in
        if s = oneI then p
        else Vector.map (fn c => IntInf.quot (c, s)) p
      end

  (* ---- Basic arithmetic ---- *)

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
          trim (Vector.tabulate (n, fn i => IntInf.+ (coeff (a, i), coeff (b, i))))
        end
    end

  fun sub (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if nb = 0 then a
      else if na = 0 then Vector.map IntInf.~ b
      else
        let
          val n = Int.max (na, nb)
        in
          trim (Vector.tabulate (n, fn i => IntInf.- (coeff (a, i), coeff (b, i))))
        end
    end

  fun neg (a : t) : t = Vector.map IntInf.~ a

  fun scale (c : IntInf.int, a : t) : t =
    if c = zeroI orelse isZero a then zero
    else if c = oneI then a
    else Vector.map (fn ci => IntInf.* (c, ci)) a

  fun shiftLeft (a : t, k : int) : t =
    if isZero a orelse k <= 0 then a
    else
      let
        val na = Vector.length a
      in
        Vector.tabulate (na + k, fn i => if i < k then zeroI else Vector.sub (a, i - k))
      end

  fun sliceVec (v : IntInf.int vector, lo : int, hi : int) : t =
    if hi <= lo then zero
    else trim (Vector.tabulate (hi - lo, fn i => Vector.sub (v, lo + i)))

  (* ---- Multiplication: schoolbook, Karatsuba, Kronecker ---- *)

  fun mulSchoolbook (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then zero
      else
        let
          val len = na + nb - 1
          val arr = Array.array (len, zeroI)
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
                      Array.update (arr, idx, IntInf.+ (cur, IntInf.* (ai, Vector.sub (b, j))));
                      inner (j + 1)
                    end
              in
                if ai = zeroI then outer (i + 1)
                else (inner 0; outer (i + 1))
              end
          val () = outer 0
        in
          trimArray (arr, len)
        end
    end

  fun mulBalancedKaratsuba (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val m = Int.min (na, nb)
    in
      if m < 24 then mulSchoolbook (a, b)
      else
        let
          val k = Int.max (na, nb) div 2
          val a0 = sliceVec (a, 0, Int.min (na, k))
          val a1 = if na > k then sliceVec (a, k, na) else zero
          val b0 = sliceVec (b, 0, Int.min (nb, k))
          val b1 = if nb > k then sliceVec (b, k, nb) else zero
          val z0 = mulBalancedKaratsuba (a0, b0)
          val z2 = mulBalancedKaratsuba (a1, b1)
          val aSum = add (a0, a1)
          val bSum = add (b0, b1)
          val z1 = sub (sub (mulBalancedKaratsuba (aSum, bSum), z0), z2)
          val len = na + nb - 1
          val arr = Array.array (len, zeroI)
          fun addAt (p : t, offset : int) =
            let
              val np = Vector.length p
              fun loop i =
                if i >= np then ()
                else
                  let
                    val idx = offset + i
                  in
                    Array.update (arr, idx, IntInf.+ (Array.sub (arr, idx), Vector.sub (p, i)));
                    loop (i + 1)
                  end
            in
              loop 0
            end
          val () = addAt (z0, 0)
          val () = addAt (z1, k)
          val () = addAt (z2, 2 * k)
        in
          trimArray (arr, len)
        end
    end

  fun mulKroneckerBalanced (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
      val len = na + nb - 1
      val () = MathBudget.checkDegree (MathBudget.default, "IntPoly.mul", len - 1)
      fun maxAbs v = Vector.foldl (fn (c, acc) =>
        let val ac = IntInf.abs c in if IntInf.> (ac, acc) then ac else acc end) zeroI v
      val maxA = maxAbs a
      val maxB = maxAbs b
    in
      if maxA = zeroI orelse maxB = zeroI then zero
      else
        let
          val bound = IntInf.* (IntInf.fromInt (Int.min (na, nb)), IntInf.* (maxA, maxB))
          val bits = bitLengthInf bound + 2
          fun pack (v : t) : IntInf.int =
            let
              fun go (lo, hi) =
                if hi <= lo then zeroI
                else if hi - lo = 1 then Vector.sub (v, lo)
                else
                  let
                    val mid = lo + (hi - lo) div 2
                    val low = go (lo, mid)
                    val high = go (mid, hi)
                  in
                    IntInf.+ (low, IntInf.<< (high, Word.fromInt ((mid - lo) * bits)))
                  end
            in
              go (0, Vector.length v)
            end
          val z = IntInf.* (pack a, pack b)
          val arr = Array.array (len, zeroI)
          fun unpack (zv : IntInf.int, offset : int, count : int) : unit =
            if count <= 0 then ()
            else if count = 1 then Array.update (arr, offset, zv)
            else
              let
                val mid = count div 2
                val sh = Word.fromInt (mid * bits)
                val base = IntInf.<< (oneI, sh)
                val mask = IntInf.- (base, oneI)
                val half = IntInf.<< (oneI, Word.fromInt (mid * bits - 1))
                val loRaw = IntInf.andb (zv, mask)
                val hiRaw = IntInf.~>> (zv, sh)
                val (lo, hi) =
                  if IntInf.>= (loRaw, half) then
                    (IntInf.- (loRaw, base), IntInf.+ (hiRaw, oneI))
                  else
                    (loRaw, hiRaw)
              in
                unpack (lo, offset, mid);
                unpack (hi, offset + mid, count - mid)
              end
          val () = unpack (z, 0, len)
        in
          trimArray (arr, len)
        end
    end

  fun mulDispatch (a : t, b : t) : t =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      if na = 0 orelse nb = 0 then zero
      else if na = 1 then scale (Vector.sub (a, 0), b)
      else if nb = 1 then scale (Vector.sub (b, 0), a)
      else
        let
          val minN = Int.min (na, nb)
          val maxN = Int.max (na, nb)
        in
          if minN < 24 then mulSchoolbook (a, b)
          else if maxN > 3 * minN then
            (* Split unbalanced larger operand into chunks of size 2 * minN *)
            let
              val (small, large) = if na <= nb then (a, b) else (b, a)
              val nSmall = Vector.length small
              val nLarge = Vector.length large
              val chunk = 2 * nSmall
              val len = na + nb - 1
              val arr = Array.array (len, zeroI)
              fun loop off =
                if off >= nLarge then ()
                else
                  let
                    val hi = Int.min (nLarge, off + chunk)
                    val part = sliceVec (large, off, hi)
                    val prod = mulDispatch (small, part)
                    val np = Vector.length prod
                    fun addLoop i =
                      if i >= np then ()
                      else
                        let
                          val idx = off + i
                        in
                          Array.update (arr, idx, IntInf.+ (Array.sub (arr, idx), Vector.sub (prod, i)));
                          addLoop (i + 1)
                        end
                  in
                    addLoop 0;
                    loop hi
                  end
              val () = loop 0
            in
              trimArray (arr, len)
            end
          else if minN < 128 then mulBalancedKaratsuba (a, b)
          else mulKroneckerBalanced (a, b)
        end
    end

  fun mul (a : t, b : t) : t = mulDispatch (a, b)

  fun pow (a : t, n : int) : t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "IntPoly.pow", "negative exponent in Z[x]")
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
                MathError.raiseError (MathError.Budget, "IntPoly.pow",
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

  (* ---- Pseudo-division and exact division ---- *)

  fun pseudoDivRem (a : t, b : t) : t * t =
    if isZero b then
      MathError.raiseError (MathError.DivByZero, "IntPoly.pseudoDivRem", "polynomial division by zero")
    else
      let
        val da = degree a
        val db = degree b
      in
        if da < db then (zero, a)
        else
          let
            val lcb = lead b
            val steps = da - db + 1
            val rArr = Array.tabulate (da + 1, fn i => coeff (a, i))
            val qArr = Array.array (steps, zeroI)
            fun step k =
              if k < db then ()
              else
                let
                  val ck = Array.sub (rArr, k)
                  val qIdx = k - db
                  fun scaleQ j =
                    if j >= steps then ()
                    else (Array.update (qArr, j, IntInf.* (lcb, Array.sub (qArr, j))); scaleQ (j + 1))
                  fun scaleR j =
                    if j >= k then ()
                    else (Array.update (rArr, j, IntInf.* (lcb, Array.sub (rArr, j))); scaleR (j + 1))
                  fun subB i =
                    if i >= db then ()
                    else
                      let
                        val idx = qIdx + i
                      in
                        Array.update (rArr, idx, IntInf.- (Array.sub (rArr, idx), IntInf.* (ck, Vector.sub (b, i))));
                        subB (i + 1)
                      end
                in
                  scaleQ (qIdx + 1);
                  Array.update (qArr, qIdx, ck);
                  scaleR 0;
                  Array.update (rArr, k, zeroI);
                  if ck <> zeroI then subB 0 else ();
                  step (k - 1)
                end
            val () = step da
          in
            (trimArray (qArr, steps), trimArray (rArr, db))
          end
      end

  fun exactDiv (a : t, b : t) : t option =
    if isZero b then NONE
    else if isZero a then SOME zero
    else
      let
        val da = degree a
        val db = degree b
      in
        if da < db then NONE
        else if db = 0 then
          let
            val c = lead b
            val qArr = Array.array (da + 1, zeroI)
            fun loop i =
              if i > da then SOME (trimArray (qArr, da + 1))
              else
                let
                  val (q, r) = IntInf.quotRem (Vector.sub (a, i), c)
                in
                  if r <> zeroI then NONE
                  else (Array.update (qArr, i, q); loop (i + 1))
                end
          in
            loop 0
          end
        else
          let
            val lcb = lead b
            val qLen = da - db + 1
            val rArr = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
            val qArr = Array.array (qLen, zeroI)
            fun step k =
              if k < db then
                let
                  fun checkZero i =
                    if i >= db then SOME (trimArray (qArr, qLen))
                    else if Array.sub (rArr, i) <> zeroI then NONE
                    else checkZero (i + 1)
                in
                  checkZero 0
                end
              else
                let
                  val rk = Array.sub (rArr, k)
                  val (qk, rem) = IntInf.quotRem (rk, lcb)
                in
                  if rem <> zeroI then NONE
                  else
                    let
                      val shift = k - db
                      val () = Array.update (qArr, shift, qk)
                      fun subLoop j =
                        if j > db then ()
                        else
                          let
                            val idx = shift + j
                          in
                            Array.update (rArr, idx,
                              IntInf.- (Array.sub (rArr, idx), IntInf.* (qk, Vector.sub (b, j))));
                            subLoop (j + 1)
                          end
                    in
                      if qk <> zeroI then subLoop 0 else ();
                      step (k - 1)
                    end
                end
          in
            step da
          end
      end

  (* ---- Modular Z/mZ[x] internal helpers ---- *)

  fun modPoly (p : t, m : IntInf.int) : t =
    trim (Vector.map (fn c => IntInf.mod (c, m)) p)

  fun centerLiftPoly (p : t, m : IntInf.int) : t =
    let
      val half = IntInf.~>> (m, 0w1)
    in
      trim (Vector.map (fn c0 =>
        let
          val c = IntInf.mod (c0, m)
        in
          if IntInf.> (c, half) then IntInf.- (c, m) else c
        end) p)
    end

  fun modAdd (a : t, b : t, m : IntInf.int) : t =
    let
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trim (Vector.tabulate (n, fn i => IntInf.mod (IntInf.+ (coeff (a, i), coeff (b, i)), m)))
    end

  fun modSub (a : t, b : t, m : IntInf.int) : t =
    let
      val n = Int.max (Vector.length a, Vector.length b)
    in
      trim (Vector.tabulate (n, fn i => IntInf.mod (IntInf.- (coeff (a, i), coeff (b, i)), m)))
    end

  fun modScale (c : IntInf.int, a : t, m : IntInf.int) : t =
    let
      val c0 = IntInf.mod (c, m)
    in
      if c0 = zeroI orelse isZero a then zero
      else trim (Vector.map (fn ai => IntInf.mod (IntInf.* (c0, ai), m)) a)
    end

  fun modMul (a : t, b : t, m : IntInf.int) : t =
    modPoly (mul (a, b), m)

  fun modDivRem (a0 : t, b0 : t, m : IntInf.int) : t * t =
    let
      val a = modPoly (a0, m)
      val b = modPoly (b0, m)
      val db = degree b
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "IntPoly.modDivRem", "division by zero modulo m")
      else
        let
          val invLc =
            case invModOpt (lead b, m) of
              SOME u => u
            | NONE => MathError.raiseError (MathError.DivByZero, "IntPoly.modDivRem", "leading coeff not invertible modulo m")
          val da = degree a
        in
          if da < db then (zero, a)
          else
            let
              val rArr = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
              val qLen = da - db + 1
              val qArr = Array.array (qLen, zeroI)
              fun step k =
                if k < db then ()
                else
                  let
                    val ck = IntInf.mod (Array.sub (rArr, k), m)
                  in
                    if ck = zeroI then step (k - 1)
                    else
                      let
                        val qk = IntInf.mod (IntInf.* (ck, invLc), m)
                        val sh = k - db
                        val () = Array.update (qArr, sh, qk)
                        fun subLoop j =
                          if j > db then ()
                          else
                            let
                              val idx = sh + j
                              val v = IntInf.mod (IntInf.- (Array.sub (rArr, idx),
                                IntInf.* (qk, Vector.sub (b, j))), m)
                            in
                              Array.update (rArr, idx, v);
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
    end

  fun modMakeMonic (a : t, p : IntInf.int) : t =
    if isZero a then zero
    else
      case invModOpt (lead a, p) of
        SOME u => modScale (u, a, p)
      | NONE => MathError.raiseError (MathError.DivByZero, "IntPoly.modMakeMonic", "leading coeff not invertible")

  fun fpGcd (a0 : t, b0 : t, p : IntInf.int) : t =
    let
      fun go (x0, y0) =
        if isZero y0 then modMakeMonic (x0, p)
        else
          let
            val (_, r) = modDivRem (x0, y0, p)
          in
            go (y0, r)
          end
    in
      go (modPoly (a0, p), modPoly (b0, p))
    end

  fun fpGcdExt (a0 : t, b0 : t, p : IntInf.int) : {g : t, u : t, v : t} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if isZero r1 then
          if isZero r0 then {g = zero, u = zero, v = zero}
          else
            let
              val invLc = Option.valOf (invModOpt (lead r0, p))
            in
              {g = modScale (invLc, r0, p),
               u = modScale (invLc, s0, p),
               v = modScale (invLc, t0, p)}
            end
        else
          let
            val (q, r2) = modDivRem (r0, r1, p)
            val s2 = modSub (s0, modMul (q, s1, p), p)
            val t2 = modSub (t0, modMul (q, t1, p), p)
          in
            go (r1, r2, s1, s2, t1, t2)
          end
    in
      go (modPoly (a0, p), modPoly (b0, p), one, zero, zero, one)
    end

  fun fpResultant (a0 : t, b0 : t, p : IntInf.int) : IntInf.int =
    let
      fun modPowInf (base, e) =
        let
          fun go (b, k, acc) =
            if k = 0 then acc
            else
              let
                val acc' = if k mod 2 = 1 then IntInf.mod (IntInf.* (acc, b), p) else acc
              in
                go (IntInf.mod (IntInf.* (b, b), p), k div 2, acc')
              end
        in
          go (IntInf.mod (base, p), e, oneI)
        end
      fun go (a, b, acc) =
        let
          val da = degree a
          val db = degree b
        in
          if da < 0 orelse db < 0 then zeroI
          else if da = 0 andalso db = 0 then acc
          else if da = 0 then IntInf.mod (IntInf.* (acc, modPowInf (lead a, db)), p)
          else if db = 0 then IntInf.mod (IntInf.* (acc, modPowInf (lead b, da)), p)
          else if da < db then
            let
              val s = if (da * db) mod 2 = 1 then IntInf.mod (IntInf.~ acc, p) else acc
            in
              go (b, a, s)
            end
          else
            let
              val (_, r) = modDivRem (a, b, p)
            in
              if isZero r then zeroI
              else
                let
                  val dr = degree r
                  val s = if (da * db) mod 2 = 1 then IntInf.mod (IntInf.~ acc, p) else acc
                  val fac = modPowInf (lead b, da - dr)
                in
                  go (b, r, IntInf.mod (IntInf.* (s, fac), p))
                end
            end
        end
    in
      go (modPoly (a0, p), modPoly (b0, p), oneI)
    end

  (* ---- Subresultant PRS & Modular CRT GCD ---- *)

  fun subresultantGcdPrim (a0 : t, b0 : t) : t =
    let
      val (a1, b1) =
        if degree a0 >= degree b0 then (primitivePart a0, primitivePart b0)
        else (primitivePart b0, primitivePart a0)
      fun loop (u, v, g, h) =
        if isZero v then primitivePart u
        else if degree v = 0 then one
        else
          let
            val du = degree u
            val dv = degree v
            val delta = du - dv
            val (_, r) = pseudoDivRem (u, v)
          in
            if isZero r then primitivePart v
            else
              let
                val denom = IntInf.* (g, powInf (h, delta))
                val rNext = Option.valOf (exactDiv (r, const denom))
                val gNext = lead v
                val hNext =
                  if delta = 0 then h
                  else if delta = 1 then gNext
                  else IntInf.quot (powInf (gNext, delta), powInf (h, delta - 1))
              in
                loop (v, rNext, gNext, hNext)
              end
          end
    in
      loop (a1, b1, oneI, oneI)
    end

  fun crtPair (a1 : IntInf.int, m1 : IntInf.int, a2 : IntInf.int, m2 : IntInf.int) : IntInf.int * IntInf.int =
    let
      val {u, ...} = extGcdInf (m1, m2)
      val diff = IntInf.mod (IntInf.- (a2, a1), m2)
      val k = IntInf.mod (IntInf.* (diff, u), m2)
      val m = IntInf.* (m1, m2)
      val res = IntInf.mod (IntInf.+ (a1, IntInf.* (m1, k)), m)
    in
      (res, m)
    end

  fun crtPoly (p1 : t, m1 : IntInf.int, p2 : t, m2 : IntInf.int) : t * IntInf.int =
    let
      val {u, ...} = extGcdInf (m1, m2)
      val m = IntInf.* (m1, m2)
      val len = Int.max (Vector.length p1, Vector.length p2)
      val combined =
        trim (Vector.tabulate (len, fn i =>
          let
            val a1 = coeff (p1, i)
            val a2 = coeff (p2, i)
            val diff = IntInf.mod (IntInf.- (a2, a1), m2)
            val k = IntInf.mod (IntInf.* (diff, u), m2)
          in
            IntInf.mod (IntInf.+ (a1, IntInf.* (m1, k)), m)
          end))
    in
      (combined, m)
    end

  val baseModPrime : IntInf.int = IntInf.fromInt 1073741789

  fun nextGoodPrime (p : IntInf.int, avoid1 : IntInf.int, avoid2 : IntInf.int) : IntInf.int =
    let
      fun search q =
        let
          val q' = Prime.nextPrime q
        in
          if IntInf.rem (avoid1, q') <> zeroI andalso IntInf.rem (avoid2, q') <> zeroI then q'
          else search (IntInf.+ (q', twoI))
        end
    in
      search p
    end

  fun gcd (a : t, b : t) : t =
    if isZero a then
      if isZero b then zero
      else if IntInf.< (lead b, zeroI) then neg b else b
    else if isZero b then
      if IntInf.< (lead a, zeroI) then neg a else a
    else
      let
        val ca = content a
        val cb = content b
        val cg = gcdInf (ca, cb)
        val pa = primitivePart a
        val pb = primitivePart b
      in
        if degree pa = 0 orelse degree pb = 0 then const cg
        else if Int.min (degree pa, degree pb) <= 4 then
          scale (cg, subresultantGcdPrim (pa, pb))
        else
          let
            val lcA = lead pa
            val lcB = lead pb
            val lcG = gcdInf (lcA, lcB)
            fun norm2Ceil v =
              let
                val sq = Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.* (c, c))) zeroI v
                val (s, r) = MathBits.sqrtInt sq
              in
                if r = zeroI then s else IntInf.+ (s, oneI)
              end
            val minNorm2 = IntInf.min (norm2Ceil pa, norm2Ceil pb)
            val maxIters = #maxIters MathBudget.default
            fun loop (pSeed, cand, candLift, prodM, bestDeg, iter) =
              if iter > maxIters then
                scale (cg, subresultantGcdPrim (pa, pb))
              else
                let
                  val p = nextGoodPrime (pSeed, lcA, lcB)
                  val gp = fpGcd (modPoly (pa, p), modPoly (pb, p), p)
                  val d = degree gp
                in
                  if d = 0 then const cg
                  else if d > bestDeg then
                    loop (IntInf.+ (p, twoI), cand, candLift, prodM, bestDeg, iter + 1)
                  else
                    let
                      val hp = modScale (IntInf.mod (lcG, p), gp, p)
                    in
                      if d < bestDeg then
                        let
                          val lifted = centerLiftPoly (hp, p)
                          val gTest = primitivePart lifted
                        in
                          if degree gTest = d andalso
                             Option.isSome (exactDiv (pa, gTest)) andalso
                             Option.isSome (exactDiv (pb, gTest)) then
                            scale (cg, gTest)
                          else
                            loop (IntInf.+ (p, twoI), hp, lifted, p, d, iter + 1)
                        end
                      else
                        let
                          val (cand', prodM') = crtPoly (cand, prodM, hp, p)
                          val lifted' = centerLiftPoly (cand', prodM')
                          val stabilized = (lifted' = candLift)
                          val bound = IntInf.* (IntInf.<< (oneI, Word.fromInt d), minNorm2)
                          val ready = stabilized orelse IntInf.> (prodM', IntInf.* (twoI, bound))
                        in
                          if ready then
                            let
                              val gTest = primitivePart lifted'
                            in
                              if degree gTest = d andalso
                                 Option.isSome (exactDiv (pa, gTest)) andalso
                                 Option.isSome (exactDiv (pb, gTest)) then
                                scale (cg, gTest)
                              else
                                loop (IntInf.+ (p, twoI), cand', lifted', prodM', d, iter + 1)
                            end
                          else
                            loop (IntInf.+ (p, twoI), cand', lifted', prodM', d, iter + 1)
                        end
                    end
                end
          in
            loop (baseModPrime, zero, zero, oneI, Int.min (degree pa, degree pb) + 1, 0)
          end
      end

  (* ---- Resultants, extended resultants, discriminants, Sylvester, Newton sums ---- *)

  fun resultant (a : t, b : t) : IntInf.int =
    let
      val da = degree a
      val db = degree b
    in
      if da < 0 orelse db < 0 then zeroI
      else if da = 0 andalso db = 0 then oneI
      else if da = 0 then powInf (lead a, db)
      else if db = 0 then powInf (lead b, da)
      else
        let
          val ca = content a
          val cb = content b
          val sA = if IntInf.< (lead a, zeroI) then IntInf.~ ca else ca
          val sB = if IntInf.< (lead b, zeroI) then IntInf.~ cb else cb
          val pa = primitivePart a
          val pb = primitivePart b
          val scaleFactor = IntInf.* (powInf (sA, db), powInf (sB, da))
          fun sumSq v = Vector.foldl (fn (c, acc) => IntInf.+ (acc, IntInf.* (c, c))) zeroI v
          val nsqA = sumSq pa
          val nsqB = sumSq pb
          val boundSq = IntInf.* (powInf (nsqA, db), powInf (nsqB, da))
          val (sqRoot, _) = MathBits.sqrtInt boundSq
          val target = IntInf.* (twoI, IntInf.+ (sqRoot, oneI))
          val lcA = lead pa
          val lcB = lead pb
          fun crtLoop (pSeed, acc, prodM) =
            if IntInf.> (prodM, target) then
              let
                val half = IntInf.~>> (prodM, 0w1)
              in
                if IntInf.> (acc, half) then IntInf.- (acc, prodM) else acc
              end
            else
              let
                val p = nextGoodPrime (pSeed, lcA, lcB)
                val rp = fpResultant (modPoly (pa, p), modPoly (pb, p), p)
                val (acc', prodM') =
                  if prodM = oneI then (rp, p)
                  else crtPair (acc, prodM, rp, p)
              in
                crtLoop (IntInf.+ (p, twoI), acc', prodM')
              end
          val resPrim = crtLoop (baseModPrime, zeroI, oneI)
        in
          IntInf.* (scaleFactor, resPrim)
        end
    end

  fun ratPolyGcdExt (a : t, b : t) : {u : Rational.t vector, v : Rational.t vector, gDeg : int} =
    let
      fun normR (v : Rational.t vector) : Rational.t vector =
        let
          fun findTop i =
            if i < 0 then ~1
            else if Rational.isZero (Vector.sub (v, i)) then findTop (i - 1)
            else i
          val top = findTop (Vector.length v - 1)
        in
          if top < 0 then Vector.fromList []
          else if top = Vector.length v - 1 then v
          else Vector.tabulate (top + 1, fn i => Vector.sub (v, i))
        end
      fun coeffR (v, i) = if i < Vector.length v then Vector.sub (v, i) else Rational.zero
      fun subR (x0, y0) =
        let
          val n = Int.max (Vector.length x0, Vector.length y0)
        in
          normR (Vector.tabulate (n, fn i => Rational.- (coeffR (x0, i), coeffR (y0, i))))
        end
      fun mulR (x0, y0) =
        let
          val nx = Vector.length x0
          val ny = Vector.length y0
        in
          if nx = 0 orelse ny = 0 then Vector.fromList []
          else
            let
              val arr = Array.array (nx + ny - 1, Rational.zero)
              fun outer i =
                if i >= nx then ()
                else
                  let
                    val xi = Vector.sub (x0, i)
                    fun inner j =
                      if j >= ny then ()
                      else
                        let
                          val idx = i + j
                        in
                          Array.update (arr, idx,
                            Rational.+ (Array.sub (arr, idx), Rational.* (xi, Vector.sub (y0, j))));
                          inner (j + 1)
                        end
                  in
                    inner 0;
                    outer (i + 1)
                  end
              val () = outer 0
            in
              normR (Array.vector arr)
            end
        end
      fun scaleR (c, x0) =
        if Rational.isZero c then Vector.fromList []
        else Vector.map (fn xi => Rational.* (c, xi)) x0
      fun divRemR (x0, y0) =
        let
          val dy = Vector.length y0 - 1
          val lcy = Vector.sub (y0, dy)
          val dx = Vector.length x0 - 1
        in
          if dx < dy then (Vector.fromList [], x0)
          else
            let
              val rArr = Array.tabulate (dx + 1, fn i => Vector.sub (x0, i))
              val qLen = dx - dy + 1
              val qArr = Array.array (qLen, Rational.zero)
              fun step k =
                if k < dy then ()
                else
                  let
                    val ck = Array.sub (rArr, k)
                  in
                    if Rational.isZero ck then step (k - 1)
                    else
                      let
                        val qk = Rational./ (ck, lcy)
                        val sh = k - dy
                        val () = Array.update (qArr, sh, qk)
                        fun subLoop j =
                          if j > dy then ()
                          else
                            let
                              val idx = sh + j
                            in
                              Array.update (rArr, idx,
                                Rational.- (Array.sub (rArr, idx), Rational.* (qk, Vector.sub (y0, j))));
                              subLoop (j + 1)
                            end
                      in
                        subLoop 0;
                        step (k - 1)
                      end
                  end
              val () = step dx
            in
              (normR (Array.vector qArr), normR (Array.vector rArr))
            end
        end
      val ra = Vector.map Rational.fromIntInf a
      val rb = Vector.map Rational.fromIntInf b
      val oneR = Vector.fromList [Rational.one]
      val zeroR = Vector.fromList []
      fun go (r0, r1, s0, s1, t0, t1) =
        if Vector.length r1 = 0 then
          let
            val d = Vector.length r0 - 1
          in
            if d <> 0 then {u = zeroR, v = zeroR, gDeg = d}
            else
              let
                val invC = Rational.inv (Vector.sub (r0, 0))
              in
                {u = scaleR (invC, s0), v = scaleR (invC, t0), gDeg = 0}
              end
          end
        else
          let
            val (q, r2) = divRemR (r0, r1)
            val s2 = subR (s0, mulR (q, s1))
            val t2 = subR (t0, mulR (q, t1))
          in
            go (r1, r2, s1, s2, t1, t2)
          end
    in
      go (ra, rb, oneR, zeroR, zeroR, oneR)
    end

  fun resultantExt (a : t, b : t) : {res : IntInf.int, u : t, v : t} =
    let
      val da = degree a
      val db = degree b
    in
      if da < 0 orelse db < 0 then {res = zeroI, u = zero, v = zero}
      else if da = 0 andalso db = 0 then
        let
          val ca = lead a
          val cb = lead b
          val {g, u, v} = extGcdInf (ca, cb)
        in
          if g <> oneI then
            MathError.raiseError (MathError.Domain, "IntPoly.resultantExt",
              "constant polynomials have non-unit GCD in Z[x]")
          else
            {res = oneI, u = const u, v = const v}
        end
      else if da = 0 then
        {res = powInf (lead a, db), u = const (powInf (lead a, db - 1)), v = zero}
      else if db = 0 then
        {res = powInf (lead b, da), u = zero, v = const (powInf (lead b, da - 1))}
      else
        let
          val res = resultant (a, b)
        in
          if res = zeroI then {res = zeroI, u = zero, v = zero}
          else
            let
              val {u = uq, v = vq, ...} = ratPolyGcdExt (a, b)
              val resR = Rational.fromIntInf res
              fun scaleToInt vR =
                trim (Vector.map (fn q => Rational.num (Rational.* (resR, q))) vR)
            in
              {res = res, u = scaleToInt uq, v = scaleToInt vq}
            end
        end
    end

  fun deriv (p : t) : t =
    let
      val n = Vector.length p
    in
      if n <= 1 then zero
      else trim (Vector.tabulate (n - 1, fn i => IntInf.* (IntInf.fromInt (i + 1), Vector.sub (p, i + 1))))
    end

  fun derivN (p : t, k : int) : t =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "IntPoly.derivN", "negative derivative order")
    else if k = 0 then p
    else if k > degree p then zero
    else
      let
        fun loop (cur, rem) = if rem = 0 then cur else loop (deriv cur, rem - 1)
      in
        loop (p, k)
      end

  fun disc (p : t) : IntInf.int =
    let
      val d = degree p
    in
      if d <= 0 then zeroI
      else if d = 1 then oneI
      else
        let
          val r = resultant (p, deriv p)
          val s = if ((d * (d - 1)) div 2) mod 2 = 1 then IntInf.~ r else r
        in
          IntInf.quot (s, lead p)
        end
    end

  fun discFactors (p : t, partial : bool) : IntInf.int * FactorInt.factorization =
    let
      val d = disc p
    in
      if d = zeroI then
        (zeroI, {sign = 0, factors = [], provenance = MathError.Proven})
      else if not partial then
        (d, FactorInt.factorInt d)
      else
        let
          val extra =
            let
              val c = IntInf.abs (content p)
              val lc = IntInf.abs (lead p)
              fun smallPrimesOf x0 =
                if IntInf.<= (x0, oneI) orelse MathBits.bitLength x0 > 64 then []
                else List.map #1 (#factors (FactorInt.factorInt x0))
            in
              smallPrimesOf c @ smallPrimesOf lc
            end
          val fac =
            FactorInt.factor
              {prove = false,
               trialLimit = SOME (IntInf.fromInt 100000),
               extraPrimes = extra,
               budget = MathBudget.default}
              d
        in
          (d, fac)
        end
    end

  fun discReduced (p : t) : IntInf.int =
    let
      val d = degree p
    in
      if d <= 0 then zeroI
      else if d = 1 then content p
      else
        let
          val c = content p
          val pp = primitivePart p
          val dp = deriv pp
          val {res, u, v} = resultantExt (pp, dp)
        in
          if res = zeroI then zeroI
          else
            let
              val absRes = IntInf.abs res
              val cg = gcdInf (absRes, gcdInf (content u, content v))
              val d0 = IntInf.quot (absRes, cg)
              val shared = gcdInf (IntInf.abs (lead pp), d0)
            in
              if shared = oneI then IntInf.* (c, d0)
              else
                (* For non-monic pp where prime l | gcd(lead pp, d0), refine local valuation mod l^e. *)
                let
                  val {factors = sharedPrimes, ...} = FactorInt.factorInt shared
                  fun valP (n, l) =
                    let
                      fun go (x0, k) =
                        if IntInf.rem (x0, l) = zeroI then go (IntInf.quot (x0, l), k + 1)
                        else (k, x0)
                    in
                      go (n, 0)
                    end
                  fun minValAtPrime (l : IntInf.int, eMax : int) : int =
                    let
                      val modE = powInf (l, eMax + 1)
                      val degMax = degree pp + (eMax + 1) * degree pp + 1
                      val numCols = degMax + 1
                      val initRows =
                        let
                          fun makeRow (poly : t, shift : int) =
                            Array.tabulate (numCols, fn col =>
                              let val degIdx = degMax - col - shift in
                                if degIdx < 0 then zeroI else IntInf.mod (coeff (poly, degIdx), modE)
                              end)
                          fun collectShifts (poly, acc) =
                            let
                              val maxSh = degMax - degree poly
                              fun go sh a = if sh > maxSh then a else go (sh + 1) (makeRow (poly, sh) :: a)
                            in
                              go 0 acc
                            end
                        in
                          collectShifts (pp, collectShifts (dp, []))
                        end
                      fun reduceRows (col, rows) =
                        if col >= numCols - 1 then rows
                        else
                          let
                            fun splitCol ([], z, nz) = (z, nz)
                              | splitCol (r :: rs, z, nz) =
                                  if Array.sub (r, col) = zeroI then splitCol (rs, r :: z, nz)
                                  else splitCol (rs, z, r :: nz)
                            val (zeros, nonzeros) = splitCol (rows, [], [])
                          in
                            case nonzeros of
                              [] => reduceRows (col + 1, rows)
                            | _ =>
                                let
                                  fun pickBest (r, []) = (r, [])
                                    | pickBest (best, r :: rs) =
                                        let
                                          val (vb, _) = valP (Array.sub (best, col), l)
                                          val (vr, _) = valP (Array.sub (r, col), l)
                                        in
                                          if vr < vb then
                                            let val (b', rest) = pickBest (r, rs) in (b', best :: rest) end
                                          else
                                            let val (b', rest) = pickBest (best, rs) in (b', r :: rest) end
                                        end
                                  val (piv, others) = pickBest (hd nonzeros, tl nonzeros)
                                  val pVal = Array.sub (piv, col)
                                  val (vp, pUnit) = valP (pVal, l)
                                  val invUnit = Option.valOf (invModOpt (pUnit, modE))
                                  val pNorm = powInf (l, vp)
                                  val () =
                                    let
                                      fun sc j =
                                        if j >= numCols then ()
                                        else (Array.update (piv, j, IntInf.mod (IntInf.* (Array.sub (piv, j), invUnit), modE)); sc (j + 1))
                                    in
                                      sc col
                                    end
                                  fun elimRow r =
                                    let
                                      val rv = Array.sub (r, col)
                                      val q = IntInf.quot (rv, pNorm)
                                      fun subLoop j =
                                        if j >= numCols then ()
                                        else
                                          (Array.update (r, j,
                                             IntInf.mod (IntInf.- (Array.sub (r, j), IntInf.* (q, Array.sub (piv, j))), modE));
                                           subLoop (j + 1))
                                    in
                                      subLoop col;
                                      r
                                    end
                                  val reducedOthers = List.map elimRow others
                                  val kerRows =
                                    if vp = 0 then []
                                    else
                                      let
                                        val mulK = powInf (l, (eMax + 1) - vp)
                                        val kRow = Array.tabulate (numCols, fn j =>
                                          if j <= col then zeroI
                                          else IntInf.mod (IntInf.* (mulK, Array.sub (piv, j)), modE))
                                        fun allZero j =
                                          if j >= numCols then true
                                          else Array.sub (kRow, j) = zeroI andalso allZero (j + 1)
                                      in
                                        if allZero (col + 1) then [] else [kRow]
                                      end
                                in
                                  reduceRows (col + 1, zeros @ kerRows @ reducedOthers)
                                end
                          end
                      val constRows = reduceRows (0, initRows)
                      val constGcd =
                        List.foldl (fn (r, g) => gcdInf (g, Array.sub (r, numCols - 1))) modE constRows
                      val (vk, _) = valP (constGcd, l)
                    in
                      Int.min (vk, eMax)
                    end
                  fun adjust ((l, _), accD) =
                    let
                      val (e0, rest) = valP (accD, l)
                    in
                      if e0 = 0 then accD
                      else
                        let
                          val vk = minValAtPrime (l, e0)
                        in
                          IntInf.* (rest, powInf (l, vk))
                        end
                    end
                  val dFinal = List.foldl adjust d0 sharedPrimes
                in
                  IntInf.* (c, dFinal)
                end
            end
        end
    end

  fun sylvesterMatrix (a : t, b : t) : IntInf.int vector vector =
    let
      val m = degree a
      val n = degree b
    in
      if m < 0 orelse n < 0 then
        MathError.raiseError (MathError.Domain, "IntPoly.sylvesterMatrix", "zero polynomial has no Sylvester matrix")
      else if m = 0 andalso n = 0 then
        Vector.fromList []
      else
        let
          val dim = m + n
        in
          Vector.tabulate (dim, fn row =>
            Vector.tabulate (dim, fn col =>
              if col < n then
                let
                  val k = m - (row - col)
                in
                  if k >= 0 andalso k <= m then Vector.sub (a, k) else zeroI
                end
              else
                let
                  val sh = col - n
                  val k = n - (row - sh)
                in
                  if k >= 0 andalso k <= n then Vector.sub (b, k) else zeroI
                end))
        end
    end

  fun newtonSym (p : t, k : int) : IntInf.int vector =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "IntPoly.newtonSym", "power sum index k must be >= 0")
    else if isZero p orelse lead p <> oneI then
      MathError.raiseError (MathError.Domain, "IntPoly.newtonSym", "requires nonzero monic polynomial")
    else
      let
        val d = degree p
        val arr = Array.array (k + 1, zeroI)
        val () = Array.update (arr, 0, IntInf.fromInt d)
        fun fill m =
          if m > k then ()
          else
            let
              val lim = Int.min (m - 1, d)
              fun sumTerms (j, acc) =
                if j > lim then acc
                else
                  let
                    val aj = coeff (p, d - j)
                    val smj = Array.sub (arr, m - j)
                  in
                    sumTerms (j + 1, IntInf.- (acc, IntInf.* (aj, smj)))
                  end
              val s0 = sumTerms (1, zeroI)
              val sm =
                if m <= d then IntInf.- (s0, IntInf.* (IntInf.fromInt m, coeff (p, d - m)))
                else s0
            in
              Array.update (arr, m, sm);
              fill (m + 1)
            end
        val () = fill 1
      in
        Array.vector arr
      end

  (* ---- Evaluation, substitution, transforms, and Hensel lifting ---- *)

  fun eval (p : t, v : IntInf.int) : IntInf.int =
    let
      val n = Vector.length p
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, IntInf.+ (IntInf.* (acc, v), Vector.sub (p, i)))
    in
      go (n - 1, zeroI)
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

  fun substPol (p : t, oldSub : t, newSub : t) : t =
    if degree oldSub <= 0 then
      MathError.raiseError (MathError.Domain, "IntPoly.substPol", "oldSub must have degree >= 1")
    else if isZero p then zero
    else if oldSub = x then subst (p, newSub)
    else
      let
        (* Remainder decomposition in Q[x], verified to land in Z[x] at the end *)
        fun normR v =
          let
            fun top i = if i < 0 then ~1 else if Rational.isZero (Vector.sub (v, i)) then top (i - 1) else i
            val t0 = top (Vector.length v - 1)
          in
            if t0 < 0 then Vector.fromList []
            else if t0 = Vector.length v - 1 then v
            else Vector.tabulate (t0 + 1, fn i => Vector.sub (v, i))
          end
        fun coeffR (v, i) = if i < Vector.length v then Vector.sub (v, i) else Rational.zero
        fun addR (x0, y0) =
          normR (Vector.tabulate (Int.max (Vector.length x0, Vector.length y0),
            fn i => Rational.+ (coeffR (x0, i), coeffR (y0, i))))
        fun mulR (x0, y0) =
          let
            val nx = Vector.length x0
            val ny = Vector.length y0
          in
            if nx = 0 orelse ny = 0 then Vector.fromList []
            else
              let
                val arr = Array.array (nx + ny - 1, Rational.zero)
                fun outer i =
                  if i >= nx then ()
                  else
                    let
                      val xi = Vector.sub (x0, i)
                      fun inner j =
                        if j >= ny then ()
                        else
                          let val idx = i + j in
                            Array.update (arr, idx,
                              Rational.+ (Array.sub (arr, idx), Rational.* (xi, Vector.sub (y0, j))));
                            inner (j + 1)
                          end
                    in inner 0; outer (i + 1) end
                val () = outer 0
              in
                normR (Array.vector arr)
              end
          end
        fun divRemR (x0, y0) =
          let
            val dy = Vector.length y0 - 1
            val lcy = Vector.sub (y0, dy)
            val dx = Vector.length x0 - 1
          in
            if dx < dy then (Vector.fromList [], x0)
            else
              let
                val rArr = Array.tabulate (dx + 1, fn i => Vector.sub (x0, i))
                val qLen = dx - dy + 1
                val qArr = Array.array (qLen, Rational.zero)
                fun step k =
                  if k < dy then ()
                  else
                    let
                      val ck = Array.sub (rArr, k)
                    in
                      if Rational.isZero ck then step (k - 1)
                      else
                        let
                          val qk = Rational./ (ck, lcy)
                          val sh = k - dy
                          val () = Array.update (qArr, sh, qk)
                          fun subLoop j =
                            if j > dy then ()
                            else
                              let val idx = sh + j in
                                Array.update (rArr, idx,
                                  Rational.- (Array.sub (rArr, idx), Rational.* (qk, Vector.sub (y0, j))));
                                subLoop (j + 1)
                              end
                        in
                          subLoop 0;
                          step (k - 1)
                        end
                    end
                val () = step dx
              in
                (normR (Array.vector qArr), normR (Array.vector rArr))
              end
          end
        val rp = Vector.map Rational.fromIntInf p
        val ro = Vector.map Rational.fromIntInf oldSub
        val rn = Vector.map Rational.fromIntInf newSub
        fun decomp cur =
          if Vector.length cur = 0 then []
          else
            let
              val (q, r) = divRemR (cur, ro)
            in
              r :: decomp q
            end
        val digits = decomp rp
        val resR =
          List.foldr (fn (r, acc) => addR (r, mulR (acc, rn))) (Vector.fromList []) digits
        val intVec =
          Vector.map (fn q =>
            if Rational.isInt q then Rational.num q
            else MathError.raiseError (MathError.Domain, "IntPoly.substPol",
              "substitution produced non-integer coefficients")) resR
      in
        trim intVec
      end

  fun recip (p : t) : t =
    let
      val n = Vector.length p
    in
      if n = 0 then zero
      else trim (Vector.tabulate (n, fn i => Vector.sub (p, n - 1 - i)))
    end

  fun toMonic (p : t) : t =
    let
      val d = degree p
    in
      if d < 0 then zero
      else if d = 0 then one
      else
        let
          val a = lead p
        in
          if a = oneI then p
          else
            let
              val arr = Array.array (d + 1, zeroI)
              val () = Array.update (arr, d, oneI)
              val () = Array.update (arr, d - 1, Vector.sub (p, d - 1))
              fun fill (k, powA) =
                if k < 0 then ()
                else
                  (Array.update (arr, k, IntInf.* (Vector.sub (p, k), powA));
                   fill (k - 1, IntInf.* (powA, a)))
              val () = fill (d - 2, a)
            in
              trimArray (arr, d + 1)
            end
        end
    end

  fun graeffe (p : t) : t =
    if isZero p then zero
    else
      let
        val n = Vector.length p
        val pEven = trim (Vector.tabulate ((n + 1) div 2, fn i => Vector.sub (p, 2 * i)))
        val pOdd = trim (Vector.tabulate (n div 2, fn i => Vector.sub (p, 2 * i + 1)))
        val e2 = mul (pEven, pEven)
        val o2 = shiftLeft (mul (pOdd, pOdd), 1)
      in
        sub (e2, o2)
      end

  fun henselLift {poly : t, factors : t list, prime : IntInf.int, liftExp : int} : t list =
    if IntInf.< (prime, twoI) then
      MathError.raiseError (MathError.Domain, "IntPoly.henselLift", "prime must be >= 2")
    else if not (Prime.isPrime prime) then
      MathError.raiseError (MathError.NotPrime, "IntPoly.henselLift", "modulus is not prime")
    else if liftExp < 1 then
      MathError.raiseError (MathError.Domain, "IntPoly.henselLift", "liftExp must be >= 1")
    else if null factors orelse degree poly < 1 then
      MathError.raiseError (MathError.Domain, "IntPoly.henselLift", "requires non-empty factors and degree >= 1")
    else if IntInf.rem (lead poly, prime) = zeroI then
      MathError.raiseError (MathError.Domain, "IntPoly.henselLift", "prime divides leading coefficient")
    else
      let
        val degSum = List.foldl (fn (f, s) => s + degree f) 0 factors
        val allNonConst = List.all (fn f => degree f >= 1 andalso IntInf.rem (lead f, prime) <> zeroI) factors
        val () =
          if not allNonConst orelse degSum <> degree poly then
            MathError.raiseError (MathError.Domain, "IntPoly.henselLift",
              "factor degrees must be >= 1 and sum to degree of poly")
          else ()
        val polyModP = modPoly (poly, prime)
        val facModP = List.map (fn f => modPoly (f, prime)) factors
        val prodModP = List.foldl (fn (f, acc) => modMul (acc, f, prime)) one facModP
        val lcPoly = lead poly
        val monicMode = (prodModP <> polyModP)
        val monicFacs = List.map (fn f => modMakeMonic (f, prime)) facModP
        val () =
          if monicMode then
            let
              val lcInvP = Option.valOf (invModOpt (lcPoly, prime))
              val polyMonicP = modScale (lcInvP, polyModP, prime)
              val prodMonicP = List.foldl (fn (f, acc) => modMul (acc, f, prime)) one monicFacs
            in
              if prodMonicP <> polyMonicP then
                MathError.raiseError (MathError.Domain, "IntPoly.henselLift",
                  "product of factors does not match poly modulo prime")
              else ()
            end
          else ()

        (* Check pairwise coprimality modulo prime *)
        fun checkCoprime [] = ()
          | checkCoprime (f :: fs) =
              if List.all (fn g => degree (fpGcd (f, g, prime)) = 0) fs then checkCoprime fs
              else MathError.raiseError (MathError.Domain, "IntPoly.henselLift",
                     "factors must be pairwise coprime modulo prime")
        val () = checkCoprime monicFacs

        val targetMod = powInf (prime, liftExp)
        val lcInvTarget = Option.valOf (invModOpt (lcPoly, targetMod))
        val targetMonic = modScale (lcInvTarget, modPoly (poly, targetMod), targetMod)

        (* Quadratic Hensel lift for two coprime monic factors g0 * h0 == f (mod prime) up to targetMod *)
        fun liftTwo (fMod : t, g0 : t, h0 : t, curMod : IntInf.int, dstMod : IntInf.int) : t * t =
          let
            val {g = gg, u = s0, v = t0} = fpGcdExt (g0, h0, curMod)
            val () =
              if degree gg <> 0 then
                MathError.raiseError (MathError.Domain, "IntPoly.henselLift", "factors not coprime")
              else ()
            fun step (g, h, s, t, m) =
              if IntInf.>= (m, dstMod) then (modPoly (g, dstMod), modPoly (h, dstMod))
              else
                let
                  val mNext =
                    let val sq = IntInf.* (m, m) in
                      if IntInf.> (sq, dstMod) then dstMod else sq
                    end
                  val fCur = modPoly (fMod, mNext)
                  val e = modSub (fCur, modMul (g, h, mNext), mNext)
                  val (q, b) = modDivRem (modMul (t, e, mNext), g, mNext)
                  val (_, a) = modDivRem (modAdd (modMul (s, e, mNext), modMul (q, h, mNext), mNext), h, mNext)
                  val g' = modAdd (g, b, mNext)
                  val h' = modAdd (h, a, mNext)
                in
                  if IntInf.>= (mNext, dstMod) then (g', h')
                  else
                    let
                      val e2 = modSub (modAdd (modMul (s, g', mNext), modMul (t, h', mNext), mNext), one, mNext)
                      val (q2, c) = modDivRem (modMul (t, e2, mNext), g', mNext)
                      val (_, ds) = modDivRem (modAdd (modMul (s, e2, mNext), modMul (q2, h', mNext), mNext), h', mNext)
                      val s' = modSub (s, ds, mNext)
                      val t' = modSub (t, c, mNext)
                    in
                      step (g', h', s', t', mNext)
                    end
                end
          in
            step (g0, h0, s0, t0, curMod)
          end

        fun liftTree (fCur : t, facsP : t list) : t list =
          case facsP of
            [] => []
          | [_] => [modPoly (fCur, targetMod)]
          | _ =>
              let
                val k = List.length facsP div 2
                val left = List.take (facsP, k)
                val right = List.drop (facsP, k)
                val g0 = List.foldl (fn (fi, acc) => modMul (acc, fi, prime)) one left
                val h0 = List.foldl (fn (fi, acc) => modMul (acc, fi, prime)) one right
                val (gLifted, hLifted) = liftTwo (fCur, g0, h0, prime, targetMod)
              in
                liftTree (gLifted, left) @ liftTree (hLifted, right)
              end

        val monicLifted = liftTree (targetMonic, monicFacs)

        val finalMod =
          if monicMode then
            case monicLifted of
              [] => []
            | f0 :: rest => modScale (lcPoly, f0, targetMod) :: rest
          else
            (* Preserve lead(f_i) mod prime, adjusting the last factor so product == poly mod targetMod *)
            let
              fun adjust ([], _, _, acc) = List.rev acc
                | adjust ([mLast], _, prodLead, acc) =
                    let
                      val invProd = Option.valOf (invModOpt (prodLead, targetMod))
                      val lastLead = IntInf.mod (IntInf.* (lcPoly, invProd), targetMod)
                    in
                      List.rev (modScale (lastLead, mLast, targetMod) :: acc)
                    end
                | adjust (m :: ms, fOrig :: fsOrig, prodLead, acc) =
                    let
                      val origLead = IntInf.mod (lead fOrig, prime)
                    in
                      adjust (ms, fsOrig, IntInf.mod (IntInf.* (prodLead, origLead), targetMod),
                              modScale (origLead, m, targetMod) :: acc)
                    end
                | adjust (_ :: _, [], _, acc) = List.rev acc
            in
              adjust (monicLifted, factors, oneI, [])
            end
      in
        List.map (fn f => centerLiftPoly (f, targetMod)) finalMod
      end

  fun toString (varName : string, p : t) : string =
    let
      val v = if String.size varName = 0 then "x" else varName
      val d = degree p
    in
      if d < 0 then "0"
      else
        let
          fun fmtTerm (k : int, c : IntInf.int, isFirst : bool) : string =
            let
              val negSign = IntInf.< (c, zeroI)
              val absC = IntInf.abs c
              val prefix =
                if isFirst then (if negSign then "-" else "")
                else (if negSign then " - " else " + ")
              val body =
                if k = 0 then intInfToAscii absC
                else
                  let
                    val xp = if k = 1 then v else v ^ "^" ^ Int.toString k
                  in
                    if absC = oneI then xp else intInfToAscii absC ^ "*" ^ xp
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
                if ck = zeroI then go (k - 1, isFirst, acc)
                else go (k - 1, false, fmtTerm (k, ck, isFirst) :: acc)
              end
        in
          go (d, true, [])
        end
    end

  val ringCtx : t RingCtx.ring_ctx = {
    name = "Z[x]",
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
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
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
    fromInt = const,
    invOpt = fn p =>
      if degree p = 0 andalso (lead p = oneI orelse lead p = IntInf.fromInt (~1)) then SOME p
      else NONE
  }
end
