(* Binary quadratic forms `a*x^2 + b*x*y + c*y^2` of positive or negative
   discriminant: Gauss composition, Shanks NUCOMP/NUDUPL, reduction with
   `SL_2(Z)` transforms, class numbers, Hurwitz class numbers, Cornacchia's
   algorithm, and representation solving. *)

structure Qfb :> QFB =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8

  datatype t = Form of {a : IntInf.int, b : IntInf.int, c : IntInf.int, d : IntInf.int}

  type sl2 = {u00 : IntInf.int, u01 : IntInf.int, u10 : IntInf.int, u11 : IntInf.int}

  type class_group_result = {
    group : AbelianGroup.t,
    generators : t list
  }

  val sl2Id : sl2 = {u00 = oneI, u01 = zeroI, u10 = zeroI, u11 = oneI}

  fun sl2Mul (m1 : sl2, m2 : sl2) : sl2 =
    {u00 = IntInf.+ (IntInf.* (#u00 m1, #u00 m2), IntInf.* (#u01 m1, #u10 m2)),
     u01 = IntInf.+ (IntInf.* (#u00 m1, #u01 m2), IntInf.* (#u01 m1, #u11 m2)),
     u10 = IntInf.+ (IntInf.* (#u10 m1, #u00 m2), IntInf.* (#u11 m1, #u10 m2)),
     u11 = IntInf.+ (IntInf.* (#u10 m1, #u01 m2), IntInf.* (#u11 m1, #u11 m2))}

  fun sl2Inv (m : sl2) : sl2 =
    {u00 = #u11 m, u01 = IntInf.~ (#u01 m), u10 = IntInf.~ (#u10 m), u11 = #u00 m}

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

  fun powMod (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    if m = oneI then zeroI
    else
      let
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' =
                if IntInf.andb (e, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, b), m)
                else acc
              val b' = IntInf.mod (IntInf.* (b, b), m)
            in
              go (b', IntInf.~>> (e, 0w1), acc')
            end
      in
        go (IntInf.mod (base, m), exp, oneI)
      end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g = oneI then IntInf.mod (u, m)
      else MathError.raiseError (MathError.DivByZero, "Qfb.invMod", "non-invertible residue")
    end

  fun floorDiv (num : IntInf.int, den : IntInf.int) : IntInf.int =
    if IntInf.> (den, zeroI) then IntInf.div (num, den)
    else IntInf.div (IntInf.~ num, IntInf.~ den)

  fun roundDiv (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val dAbs = IntInf.abs den
      val nAbs = IntInf.abs num
      val q = IntInf.quot (IntInf.+ (IntInf.* (twoI, nAbs), dAbs), IntInf.* (twoI, dAbs))
      val sameSign = (IntInf.>= (num, zeroI)) = (IntInf.> (den, zeroI))
    in
      if sameSign then q else IntInf.~ q
    end

  (* ---- Construction and inspection ---- *)

  fun make (a : IntInf.int, b : IntInf.int, c : IntInf.int) : t =
    let
      val d = IntInf.- (IntInf.* (b, b), IntInf.* (fourI, IntInf.* (a, c)))
    in
      if d = zeroI orelse Option.isSome (MathBits.isSquare d) then
        MathError.raiseError
          (MathError.Domain, "Qfb.make", "discriminant must not be zero or a perfect square")
      else
        Form {a = a, b = b, c = c, d = d}
    end

  fun coeffs (Form {a, b, c, ...} : t) : IntInf.int * IntInf.int * IntInf.int = (a, b, c)
  fun disc (Form {d, ...} : t) : IntInf.int = d
  fun isPositiveDefinite (Form {a, d, ...} : t) : bool = IntInf.< (d, zeroI) andalso IntInf.> (a, zeroI)

  fun eval (Form {a, b, c, ...} : t, x : IntInf.int, y : IntInf.int) : IntInf.int =
    let
      val x2 = IntInf.* (x, x)
      val xy = IntInf.* (x, y)
      val y2 = IntInf.* (y, y)
    in
      IntInf.+ (IntInf.* (a, x2), IntInf.+ (IntInf.* (b, xy), IntInf.* (c, y2)))
    end

  (* ---- Reduction and SL_2(Z) equivalence ---- *)

  fun isIndefReduced (a : IntInf.int, b : IntInf.int, sD : IntInf.int) : bool =
    if IntInf.<= (b, zeroI) orelse IntInf.> (b, sD) then false
    else
      let
        val twoAbsA = IntInf.* (twoI, IntInf.abs a)
      in
        if IntInf.<= (twoAbsA, sD) then IntInf.> (b, IntInf.- (sD, twoAbsA))
        else IntInf.>= (b, IntInf.- (twoAbsA, sD))
      end

  fun rhoStepSl2 (Form {a, b, c, d} : t, sD : IntInf.int) : t * sl2 =
    let
      val cAbs = IntInf.abs c
      val delta =
        if IntInf.> (cAbs, sD) then roundDiv (b, IntInf.* (twoI, c))
        else
          let
            val k = floorDiv (IntInf.+ (sD, b), IntInf.* (twoI, cAbs))
          in
            if IntInf.> (c, zeroI) then k else IntInf.~ k
          end
      val a' = c
      val b' = IntInf.+ (IntInf.~ b, IntInf.* (twoI, IntInf.* (c, delta)))
      val c' = IntInf.+ (IntInf.- (a, IntInf.* (b, delta)), IntInf.* (c, IntInf.* (delta, delta)))
      val mat = {u00 = zeroI, u01 = IntInf.fromInt ~1, u10 = oneI, u11 = delta}
    in
      (Form {a = a', b = b', c = c', d = d}, mat)
    end

  fun redSl2 (q as Form {a, b, c, d} : t) : t * sl2 =
    if IntInf.< (d, zeroI) then
      let
        val negDef = IntInf.< (a, zeroI)
        fun go (curA, curB, curC, m) =
          let
            val absA = IntInf.abs curA
            val twoA = IntInf.* (twoI, absA)
            val q0 = IntInf.quot (curB, twoA)
            val b0 = IntInf.- (curB, IntInf.* (twoA, q0))
            val (qShift, b1) =
              if IntInf.> (b0, absA) then (IntInf.+ (q0, oneI), IntInf.- (b0, twoA))
              else if IntInf.<= (b0, IntInf.~ absA) then (IntInf.- (q0, oneI), IntInf.+ (b0, twoA))
              else (q0, b0)
            val qSigned = if negDef then IntInf.~ qShift else qShift
            val c1 = IntInf.+ (IntInf.- (curC, IntInf.* (curB, qSigned)), IntInf.* (curA, IntInf.* (qSigned, qSigned)))
            val m1 =
              if qSigned = zeroI then m
              else sl2Mul (m, {u00 = oneI, u01 = IntInf.~ qSigned, u10 = zeroI, u11 = oneI})
            val absC = IntInf.abs c1
          in
            if IntInf.> (absA, absC) orelse (absA = absC andalso IntInf.< (b1, zeroI)) then
              let
                val m2 = sl2Mul (m1, {u00 = zeroI, u01 = IntInf.fromInt ~1, u10 = oneI, u11 = zeroI})
              in
                go (c1, IntInf.~ b1, curA, m2)
              end
            else
              (Form {a = curA, b = b1, c = c1, d = d}, m1)
          end
      in
        go (a, b, c, sl2Id)
      end
    else
      let
        val sD = #1 (MathBits.sqrtInt d)
        fun go (cur as Form {a = curA, b = curB, ...}, m) =
          if isIndefReduced (curA, curB, sD) then (cur, m)
          else
            let
              val (nxt, stepM) = rhoStepSl2 (cur, sD)
            in
              go (nxt, sl2Mul (m, stepM))
            end
      in
        go (q, sl2Id)
      end

  fun red (q : t) : t = #1 (redSl2 q)

  (* ---- Composition and exponentiation ---- *)

  fun rawPrincipalForm (d : IntInf.int) : t =
    let
      val b = IntInf.andb (d, oneI)
      val c = IntInf.quot (IntInf.- (b, d), fourI)
    in
      Form {a = oneI, b = b, c = c, d = d}
    end

  fun validateDisc (oper : string, d : IntInf.int) : unit =
    let
      val m4 = IntInf.mod (d, fourI)
    in
      if d = zeroI orelse (m4 <> zeroI andalso m4 <> oneI) orelse Option.isSome (MathBits.isSquare d) then
        MathError.raiseError (MathError.Domain, oper, "invalid non-square discriminant")
      else ()
    end

  fun principalForm (d : IntInf.int) : t =
    (validateDisc ("Qfb.principalForm", d);
     red (rawPrincipalForm d))

  fun compRaw (Form {a = a1, b = b1, c = c1, d = d1} : t, Form {a = a2, b = b2, c = c2, d = d2} : t) : t =
    if d1 <> d2 then
      MathError.raiseError (MathError.RingMismatch, "Qfb.compRaw", "form discriminants do not match")
    else
      let
        val s = IntInf.quot (IntInf.+ (b1, b2), twoI)
        val n = IntInf.quot (IntInf.- (b2, b1), twoI)
        val {g = g1, u = _, v = v1} = FactorInt.gcdExt (a1, a2)
        val {g = d, u = u2, v = w} = FactorInt.gcdExt (g1, s)
        val v = IntInf.* (u2, v1)
        val by = IntInf.quot (a1, d)
        val cy = IntInf.quot (a2, d)
        val byAbs = IntInf.abs by
        val t = IntInf.mod (IntInf.- (IntInf.~ (IntInf.* (v, n)), IntInf.* (w, c2)), byAbs)
        val a3 = IntInf.* (by, cy)
        val b3 = IntInf.+ (b2, IntInf.* (twoI, IntInf.* (cy, t)))
        val c3 = IntInf.quot (IntInf.- (IntInf.* (b3, b3), d1), IntInf.* (fourI, a3))
      in
        Form {a = a3, b = b3, c = c3, d = d1}
      end

  fun comp (q1 : t, q2 : t) : t = red (compRaw (q1, q2))

  fun nucomp (q1 as Form {d = d1, ...} : t, q2 as Form {d = d2, ...} : t, l : IntInf.int) : t =
    if d1 <> d2 then
      MathError.raiseError (MathError.RingMismatch, "Qfb.nucomp", "form discriminants do not match")
    else
      let
        val Form {a = a10, b = b10, c = c10, ...} = q1
        val Form {a = a20, b = b20, c = c20, ...} = q2
        val (a1, b1, _, a2, b2, c2) =
          if IntInf.< (IntInf.abs a10, IntInf.abs a20) then (a20, b20, c20, a10, b10, c10)
          else (a10, b10, c10, a20, b20, c20)
        val s = IntInf.quot (IntInf.+ (b1, b2), twoI)
        val n = IntInf.quot (IntInf.- (b2, b1), twoI)
        val {g = g1, u = _, v = v1g} = FactorInt.gcdExt (a1, a2)
        val {g = d, u = u2, v = w} = FactorInt.gcdExt (g1, s)
        val v = IntInf.* (u2, v1g)
        val by = IntInf.quot (a1, d)
        val cy = IntInf.quot (a2, d)
        val bx = IntInf.mod (IntInf.- (IntInf.~ (IntInf.* (v, n)), IntInf.* (w, c2)), IntInf.abs by)
        val lEff = IntInf.max (zeroI, l)
        fun euclid (r0, r1, v0, v1, i) =
          if IntInf.<= (IntInf.abs r1, lEff) then (r0, r1, v0, v1, i)
          else
            let
              val (q, r2) = IntInf.quotRem (r0, r1)
              val v2 = IntInf.- (v0, IntInf.* (q, v1))
            in
              euclid (r1, r2, v1, v2, i + 1)
            end
        val (r0, r1, v0, v1, i) = euclid (by, bx, zeroI, oneI, 0)
      in
        if i = 0 then comp (q1, q2)
        else
          let
            val m1 = IntInf.quot (IntInf.+ (IntInf.* (cy, r1), IntInf.* (n, v1)), by)
            val m2 = IntInf.quot (IntInf.+ (IntInf.* (s, r1), IntInf.* (c2, IntInf.* (d, v1))), by)
            val aNew = IntInf.+ (IntInf.* (r1, m1), IntInf.* (v1, m2))
          in
            if aNew = zeroI then comp (q1, q2)
            else
              let
                val bShift = if i mod 2 = 1 then b1 else IntInf.~ b1
                val bNew = IntInf.- (IntInf.* (twoI, IntInf.+ (IntInf.* (r0, m1), IntInf.* (v0, m2))), bShift)
                val cNew = IntInf.quot (IntInf.- (IntInf.* (bNew, bNew), d1), IntInf.* (fourI, aNew))
                val formNew =
                  if i mod 2 = 0 then Form {a = cNew, b = bNew, c = aNew, d = d1}
                  else Form {a = aNew, b = bNew, c = cNew, d = d1}
              in
                red formNew
              end
          end
      end

  fun formInv (Form {a, b, c, d} : t) : t = Form {a = a, b = IntInf.~ b, c = c, d = d}

  fun powWith (mulFn : t * t -> t) (q as Form {d, ...} : t, n : IntInf.int) : t =
    let
      val idForm = red (principalForm d)
    in
      if n = zeroI then idForm
      else
        let
          val (base, exp) = if IntInf.< (n, zeroI) then (formInv q, IntInf.~ n) else (q, n)
          fun go (b, e, acc) =
            if e = zeroI then acc
            else
              let
                val acc' = if IntInf.andb (e, oneI) <> zeroI then mulFn (acc, b) else acc
                val e' = IntInf.~>> (e, 0w1)
                val b' = if e' = zeroI then b else mulFn (b, b)
              in
                go (b', e', acc')
              end
        in
          go (base, exp, idForm)
        end
    end

  fun pow (q : t, n : IntInf.int) : t = powWith comp (q, n)

  fun powRaw (q as Form {d, ...} : t, n : IntInf.int) : t =
    if n = zeroI then rawPrincipalForm d
    else
      let
        val (base, exp) = if IntInf.< (n, zeroI) then (formInv q, IntInf.~ n) else (q, n)
        fun go (b, e, acc) =
          if e = zeroI then acc
          else
            let
              val acc' = if IntInf.andb (e, oneI) <> zeroI then compRaw (acc, b) else acc
              val e' = IntInf.~>> (e, 0w1)
              val b' = if e' = zeroI then b else compRaw (b, b)
            in
              go (b', e', acc')
            end
      in
        go (base, exp, rawPrincipalForm d)
      end

  fun nupow (q : t, n : IntInf.int, l : IntInf.int) : t =
    powWith (fn (x, y) => nucomp (x, y, l)) (q, n)

  (* ---- Modular square roots (Tonelli-Shanks + Hensel + CRT) ---- *)

  fun sqrtModOddPrime (a : IntInf.int, p : IntInf.int) : IntInf.int list =
    case Prime.sqrtMod (a, p) of
      NONE => []
    | SOME r =>
        let
          val r2 = IntInf.mod (IntInf.- (p, r), p)
        in
          if r = r2 then [r]
          else if IntInf.< (r, r2) then [r, r2]
          else [r2, r]
        end

  fun dedupSorted (xs : IntInf.int list) : IntInf.int list =
    let
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let
              fun split ([], ls, rs) = (ls, rs)
                | split ([a], ls, rs) = (a :: ls, rs)
                | split (a :: b :: rest, ls, rs) = split (rest, a :: ls, b :: rs)
              fun merge ([], bs) = bs
                | merge (as', []) = as'
                | merge (a :: as', b :: bs) =
                    case IntInf.compare (a, b) of
                      LESS => a :: merge (as', b :: bs)
                    | GREATER => b :: merge (a :: as', bs)
                    | EQUAL => a :: merge (as', bs)
              val (l, r) = split (ys, [], [])
            in
              merge (sort l, sort r)
            end
    in
      sort xs
    end

  fun sqrtModOddPrimePower (a : IntInf.int, p : IntInf.int, e : int) : IntInf.int list =
    let
      val q = powInf (p, e)
      val a0 = IntInf.mod (a, q)
    in
      if a0 = zeroI then
        let
          val halfUp = (e + 1) div 2
          val step = powInf (p, halfUp)
          val count = powInf (p, e - halfUp)
          val cap = #maxIters MathBudget.default
          fun gen (k, acc) =
            if IntInf.>= (k, count) then List.rev acc
            else if IntInf.> (k, IntInf.fromInt cap) then
              MathError.raiseError (MathError.Budget, "Qfb.sqrtMod", "too many modular square roots")
            else gen (IntInf.+ (k, oneI), IntInf.* (k, step) :: acc)
        in
          gen (zeroI, [])
        end
      else
        let
          val (v, u) = Option.valOf (MathBits.valuation (a0, p))
        in
          if v mod 2 = 1 then []
          else
            let
              val w = v div 2
              val eRem = e - v
              val qRem = powInf (p, eRem)
              val uMod = IntInf.mod (u, qRem)
              val baseRoots = sqrtModOddPrime (uMod, p)
              fun liftRoot (r1 : IntInf.int) : IntInf.int =
                let
                  fun step (k, cur, pPow) =
                    if k >= eRem then cur
                    else
                      let
                        val nextPow = IntInf.* (pPow, p)
                        val fx = IntInf.mod (IntInf.- (IntInf.* (cur, cur), uMod), nextPow)
                        val dfInv = invMod (IntInf.* (twoI, cur), p)
                        val delta = IntInf.mod (IntInf.* (IntInf.~ (IntInf.quot (fx, pPow)), dfInv), p)
                        val cur' = IntInf.mod (IntInf.+ (cur, IntInf.* (delta, pPow)), nextPow)
                      in
                        step (k + 1, cur', nextPow)
                      end
                in
                  step (1, r1, p)
                end
              val lifted = List.map liftRoot baseRoots
              val pW = powInf (p, w)
              val count = pW
              val cap = #maxIters MathBudget.default
              fun expand (r, k, acc) =
                if IntInf.>= (k, count) then acc
                else if IntInf.> (k, IntInf.fromInt cap) then
                  MathError.raiseError (MathError.Budget, "Qfb.sqrtMod", "too many modular square roots")
                else
                  expand (r, IntInf.+ (k, oneI), IntInf.* (pW, IntInf.+ (r, IntInf.* (k, qRem))) :: acc)
            in
              dedupSorted (List.foldl (fn (r, acc) => expand (r, zeroI, acc)) [] lifted)
            end
        end
    end

  fun sqrtModTwoPower (a : IntInf.int, e : int) : IntInf.int list =
    if e <= 0 then [zeroI]
    else if e <= 6 then
      let
        val m = IntInf.toInt (IntInf.<< (oneI, Word.fromInt e))
        val a0 = IntInf.mod (a, IntInf.fromInt m)
        fun scan (x, acc) =
          if x >= m then List.rev acc
          else
            let
              val xI = IntInf.fromInt x
            in
              if IntInf.mod (IntInf.* (xI, xI), IntInf.fromInt m) = a0 then scan (x + 1, xI :: acc)
              else scan (x + 1, acc)
            end
      in
        scan (0, [])
      end
    else
      let
        val q = IntInf.<< (oneI, Word.fromInt e)
        val a0 = IntInf.mod (a, q)
      in
        if a0 = zeroI then
          let
            val halfUp = (e + 1) div 2
            val step = IntInf.<< (oneI, Word.fromInt halfUp)
            val count = IntInf.<< (oneI, Word.fromInt (e - halfUp))
            val cap = IntInf.fromInt (#maxIters MathBudget.default)
            fun gen (k, acc) =
              if IntInf.>= (k, count) then List.rev acc
              else if IntInf.> (k, cap) then
                MathError.raiseError (MathError.Budget, "Qfb.sqrtMod", "too many modular square roots")
              else gen (IntInf.+ (k, oneI), IntInf.* (k, step) :: acc)
          in
            gen (zeroI, [])
          end
        else
          let
            val (v, u) = Option.valOf (MathBits.valuation (a0, twoI))
          in
            if v mod 2 = 1 then []
            else
              let
                val w = v div 2
                val eRem = e - v
                val qRem = IntInf.<< (oneI, Word.fromInt eRem)
                val uMod = IntInf.mod (u, qRem)
                val baseRoots =
                  if eRem <= 4 then sqrtModTwoPower (uMod, eRem)
                  else if IntInf.andb (uMod, IntInf.fromInt 7) <> oneI then []
                  else
                    let
                      fun lift (k, x, twoK) =
                        if k >= eRem then x
                        else
                          let
                            val diff = IntInf.mod (IntInf.- (IntInf.* (x, x), uMod), IntInf.* (twoI, twoK))
                            val x' =
                              if diff <> zeroI then IntInf.+ (x, IntInf.quot (twoK, twoI))
                              else x
                          in
                            lift (k + 1, x', IntInf.* (twoI, twoK))
                          end
                      val xBase = lift (3, oneI, eightI)
                      val halfQ = IntInf.quot (qRem, twoI)
                    in
                      dedupSorted
                        [IntInf.mod (xBase, qRem),
                         IntInf.mod (IntInf.- (qRem, xBase), qRem),
                         IntInf.mod (IntInf.+ (xBase, halfQ), qRem),
                         IntInf.mod (IntInf.- (halfQ, xBase), qRem)]
                    end
                val pW = IntInf.<< (oneI, Word.fromInt w)
                val count = pW
                val cap = IntInf.fromInt (#maxIters MathBudget.default)
                fun expand (r, k, acc) =
                  if IntInf.>= (k, count) then acc
                  else if IntInf.> (k, cap) then
                    MathError.raiseError (MathError.Budget, "Qfb.sqrtMod", "too many modular square roots")
                  else
                    expand (r, IntInf.+ (k, oneI), IntInf.* (pW, IntInf.+ (r, IntInf.* (k, qRem))) :: acc)
              in
                dedupSorted (List.foldl (fn (r, acc) => expand (r, zeroI, acc)) [] baseRoots)
              end
          end
      end

  fun allSqrtsMod (a : IntInf.int, m : IntInf.int) : IntInf.int list =
    if m = oneI then [zeroI]
    else
      let
        val {factors, ...} = FactorInt.factorInt m
        val cap = #maxIters MathBudget.default
        fun combine (accEqs, (p, e)) =
          let
            val q = powInf (p, e)
            val rz = Zn.make q
            val rs = if p = twoI then sqrtModTwoPower (a, e) else sqrtModOddPrimePower (a, p, e)
          in
            if null rs then []
            else
              let
                fun addRoot (r, accPair) =
                  List.foldl
                    (fn ((rAcc, xAcc), (o2, len2)) =>
                      if len2 > cap then
                        MathError.raiseError (MathError.Budget, "Qfb.allSqrtsMod", "CRT root count exceeded budget")
                      else
                        case Zn.chinese ((rAcc, xAcc), (rz, Zn.ofInt (rz, r))) of
                          SOME pair => (pair :: o2, len2 + 1)
                        | NONE => (o2, len2))
                    accPair accEqs
              in
                #1 (List.foldl addRoot ([], 0) rs)
              end
          end
      in
        case factors of
          [] => [zeroI]
        | (p0, e0) :: rest =>
            let
              val q0 = powInf (p0, e0)
              val r0 = Zn.make q0
              val rs0 = if p0 = twoI then sqrtModTwoPower (a, e0) else sqrtModOddPrimePower (a, p0, e0)
              val initEqs = List.map (fn x => (r0, Zn.ofInt (r0, x))) rs0
              val finalEqs = List.foldl (fn (pe, eqs) => if null eqs then [] else combine (eqs, pe)) initEqs rest
            in
              dedupSorted (List.map (fn (_, x) => Zn.lift x) finalEqs)
            end
      end

  fun primeForm (d : IntInf.int, p : IntInf.int) : t option =
    let
      val m4 = IntInf.mod (d, fourI)
    in
      if d = zeroI orelse (m4 <> zeroI andalso m4 <> oneI) orelse Option.isSome (MathBits.isSquare d) then
        MathError.raiseError (MathError.Domain, "Qfb.primeForm", "invalid discriminant")
      else if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.Domain, "Qfb.primeForm", "p must be prime")
      else if ArithFn.kronecker (d, p) = ~1 then NONE
      else if p = twoI then
        let
          val m8 = IntInf.toInt (IntInf.mod (d, eightI))
          val b =
            if m8 = 1 then oneI
            else if m8 = 0 then zeroI
            else twoI
          val c = IntInf.quot (IntInf.- (IntInf.* (b, b), d), eightI)
        in
          if FactorInt.gcd (twoI, FactorInt.gcd (b, c)) <> oneI then NONE
          else SOME (Form {a = twoI, b = b, c = c, d = d})
        end
      else
        let
          val dModP = IntInf.mod (d, p)
          val b0 =
            if dModP = zeroI then zeroI
            else hd (sqrtModOddPrime (dModP, p))
          val b =
            if IntInf.andb (IntInf.- (b0, d), oneI) <> zeroI then IntInf.- (p, b0)
            else b0
          val c = IntInf.quot (IntInf.- (IntInf.* (b, b), d), IntInf.* (fourI, p))
        in
          if FactorInt.gcd (p, FactorInt.gcd (b, c)) <> oneI then NONE
          else SOME (Form {a = p, b = b, c = c, d = d})
        end
    end

  (* ---- Class numbers and Hurwitz class numbers ---- *)

  local
    fun formCompare (Form {a = a1, b = b1, c = c1, ...}, Form {a = a2, b = b2, c = c2, ...}) : order =
      case IntInf.compare (a1, a2) of
        EQUAL =>
          (case IntInf.compare (b1, b2) of
             EQUAL => IntInf.compare (c1, c2)
           | ord => ord)
      | ord => ord

    fun sortForms [] = []
      | sortForms [x] = [x]
      | sortForms xs =
          let
            fun split ([], l, r) = (l, r)
              | split ([a], l, r) = (a :: l, r)
              | split (a :: b :: rest, l, r) = split (rest, a :: l, b :: r)
            fun merge ([], ys) = ys
              | merge (xs, []) = xs
              | merge (x :: xs', y :: ys') =
                  case formCompare (x, y) of
                    GREATER => y :: merge (x :: xs', ys')
                  | _ => x :: merge (xs', y :: ys')
            val (l, r) = split (xs, [], [])
          in
            merge (sortForms l, sortForms r)
          end

    fun countNegSmall (d : IntInf.int) : IntInf.int =
      let
        val n = IntInf.~ d
        val maxA = #1 (MathBits.sqrtInt (IntInf.quot (n, threeI)))
        val bStart = IntInf.andb (n, oneI)
        fun loopA (a, acc) =
          if IntInf.> (a, maxA) then acc
          else
            let
              val fourA = IntInf.* (fourI, a)
              fun loopB (b, bAcc) =
                if IntInf.> (b, a) then bAcc
                else
                  let
                    val (c, r) = IntInf.quotRem (IntInf.+ (IntInf.* (b, b), n), fourA)
                  in
                    if r <> zeroI orelse IntInf.< (c, a) then loopB (IntInf.+ (b, twoI), bAcc)
                    else
                      let
                        val g = FactorInt.gcd (a, FactorInt.gcd (b, c))
                        val add =
                          if g <> oneI then zeroI
                          else if b = zeroI orelse b = a orelse a = c then oneI
                          else twoI
                      in
                        loopB (IntInf.+ (b, twoI), IntInf.+ (bAcc, add))
                      end
                  end
            in
              loopA (IntInf.+ (a, oneI), loopB (bStart, acc))
            end
      in
        loopA (oneI, zeroI)
      end

    fun wNeg (d : IntInf.int) : IntInf.int =
      if d = IntInf.fromInt ~3 then IntInf.fromInt 6
      else if d = IntInf.fromInt ~4 then fourI
      else twoI

    val piReal : real = 3.14159265358979323846
    val sqrtPiReal : real = 1.77245385090551602730
    val eulerGammaReal : real = 0.57721566490153286061

    fun erfcReal (x : real) : real =
      if x <= 0.0 then 1.0
      else if x > 26.5 then 0.0
      else if x < 2.2 then
        let
          val twoX2 = 2.0 * x * x
          fun loop (k, term, s) =
            if Real.abs term <= 1e~16 * Real.abs s then s
            else
              let
                val nextTerm = term * twoX2 / Real.fromInt (2 * k + 1)
              in
                loop (k + 1, nextTerm, s + nextTerm)
              end
          val erfVal = (2.0 / sqrtPiReal) * Math.exp (~(x * x)) * loop (1, x, x)
        in
          Real.max (0.0, 1.0 - erfVal)
        end
      else
        let
          val tiny = 1e~300
          fun cf (m, f, c, d) =
            if m >= 200 then f
            else
              let
                val am = 0.5 * Real.fromInt m
                val d0 = x + am * d
                val d1 = 1.0 / (if Real.abs d0 < tiny then tiny else d0)
                val c0 = x + am / c
                val c1 = if Real.abs c0 < tiny then tiny else c0
                val delta = c1 * d1
                val f1 = f * delta
              in
                if Real.abs (delta - 1.0) < 1e~15 then f1
                else cf (m + 1, f1, c1, d1)
              end
          val fVal = cf (1, 1.0 / x, 1.0 / tiny, 1.0 / x)
        in
          (Math.exp (~(x * x)) / sqrtPiReal) * fVal
        end

    fun exp1Real (x : real) : real =
      if x > 700.0 then 0.0
      else if x <= 1.5 then
        let
          fun loop (k, term, s) =
            let
              val s' = s + term / Real.fromInt k
            in
              if Real.abs term <= 1e~16 * Real.max (1.0, Real.abs s') then s'
              else
                let
                  val k' = k + 1
                  val term' = term * (~x) / Real.fromInt k'
                in
                  loop (k', term', s')
                end
            end
        in
          ~eulerGammaReal - Math.ln x - loop (1, ~x, 0.0)
        end
      else
        let
          val tiny = 1e~300
          val b0 = x + 1.0
          fun cf (m, f, c, d) =
            if m >= 300 then f
            else
              let
                val mf = Real.fromInt m
                val am = ~(mf * mf)
                val bm = x + 2.0 * mf + 1.0
                val d0 = bm + am * d
                val d1 = 1.0 / (if Real.abs d0 < tiny then tiny else d0)
                val c0 = bm + am / c
                val c1 = if Real.abs c0 < tiny then tiny else c0
                val delta = c1 * d1
                val f1 = f * delta
              in
                if Real.abs (delta - 1.0) < 1e~15 then f1
                else cf (m + 1, f1, c1, d1)
              end
          val fVal = cf (1, 1.0 / b0, 1.0 / tiny, 1.0 / b0)
        in
          Math.exp (~x) * fVal
        end

    fun l1Approx (d0 : IntInf.int, bound : int) : real =
      let
        val ps = Prime.primesInRange (twoI, IntInf.fromInt bound)
      in
        Vector.foldl
          (fn (p, acc) =>
            let
              val k = ArithFn.kronecker (d0, p)
              val pf = Real.fromInt (IntInf.toInt p)
            in
              acc * (pf / (pf - Real.fromInt k))
            end)
          1.0 ps
      end

    val lavrikMaxDisc : IntInf.int = IntInf.fromInt 1000000000

    (* Exact Lavrik/Cohen series for h(d0) with fundamental d0 < 0 and |d0| <= 10^9. *)
    fun hNegLavrik (d0 : IntInf.int) : IntInf.int option =
      let
        val absD = IntInf.abs d0
      in
        if IntInf.> (absD, lavrikMaxDisc) then NONE
        else
          let
            val dReal = Real.fromLargeInt (IntInf.toLarge absD)
            val c = Math.sqrt (piReal / dReal)
            val cap = Real.ceil (4.5 / c) + 5
            fun loop (n, s1, s2) =
              if n > cap then (s1, s2)
              else
                let
                  val chi = ArithFn.kronecker (d0, IntInf.fromInt n)
                in
                  if chi = 0 then loop (n + 1, s1, s2)
                  else
                    let
                      val nf = Real.fromInt n
                      val chif = Real.fromInt chi
                      val x = nf * c
                    in
                      loop (n + 1,
                            s1 + chif * erfcReal x,
                            s2 + (chif / nf) * Math.exp (~(x * x)))
                    end
                end
            val (s1, s2) = loop (1, 0.0, 0.0)
            val wReal = Real.fromInt (IntInf.toInt (wNeg d0))
            val hVal = 0.5 * wReal * (s1 + (Math.sqrt dReal / piReal) * s2)
            val rounded = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST hVal)
            val err = Real.abs (hVal - Real.fromLargeInt (IntInf.toLarge rounded))
          in
            if IntInf.>= (rounded, oneI) andalso err < 1e~3 then SOME rounded
            else NONE
          end
      end

    (* Exact Lavrik/Cohen series for L(1, chi_{d0}) with fundamental d0 > 0. *)
    fun l1PosExact (d0 : IntInf.int) : real =
      if IntInf.> (d0, lavrikMaxDisc) then l1Approx (d0, 20000)
      else
        let
          val dReal = Real.fromLargeInt (IntInf.toLarge d0)
          val c = Math.sqrt (piReal / dReal)
          val cap = Real.ceil (4.5 / c) + 5
          fun loop (n, s1, s2) =
            if n > cap then (s1, s2)
            else
              let
                val chi = ArithFn.kronecker (d0, IntInf.fromInt n)
              in
                if chi = 0 then loop (n + 1, s1, s2)
                else
                  let
                    val nf = Real.fromInt n
                    val chif = Real.fromInt chi
                    val x = nf * c
                  in
                    loop (n + 1,
                          s1 + (chif / nf) * erfcReal x,
                          s2 + chif * exp1Real (x * x))
                  end
              end
          val (s1, s2) = loop (1, 0.0, 0.0)
        in
          s1 + s2 / Math.sqrt dReal
        end

    fun classNoNegFund (d0 : IntInf.int) : IntInf.int =
      if IntInf.<= (IntInf.abs d0, IntInf.fromInt 20000) then countNegSmall d0
      else
        case hNegLavrik d0 of
          SOME h => h
        | NONE =>
        let
          val absD = IntInf.abs d0
          val absDReal = Real.fromLargeInt (IntInf.toLarge absD)
          val wReal = Real.fromInt (IntInf.toInt (wNeg d0))
          val l1 = l1Approx (d0, 16000)
          val hEst = (wReal * Math.sqrt absDReal / (2.0 * piReal)) * l1
          val lBound0 = IntInf.max (oneI, IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEGINF (0.75 * hEst)))
          val uBound0 = IntInf.max (twoI, IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_POSINF (1.25 * hEst)))
          (* Genus theory lower divisor: 2^(omega(d0) - 1) | h(d0) for fundamental d0 < 0 *)
          val nPrimesD0 = List.length (#factors (FactorInt.factorInt absD))
          val genusMod =
            if nPrimesD0 > 1 then IntInf.<< (oneI, Word.fromInt (nPrimesD0 - 1))
            else oneI
          (* Find prime forms with (d0/p) = 1 *)
          fun nextGen pStart =
            let
              val p = Prime.nextPrime pStart
            in
              if ArithFn.kronecker (d0, p) = 1 then
                (case primeForm (d0, p) of
                   SOME f => (red f, IntInf.+ (p, oneI))
                 | NONE => nextGen (IntInf.+ (p, oneI)))
              else nextGen (IntInf.+ (p, oneI))
            end
          val lParam = #1 (MathBits.sqrtInt (#1 (MathBits.sqrtInt (IntInf.quot (absD, fourI)))))
          fun mulForm (x, y) = nucomp (x, y, lParam)
          val idF = red (principalForm d0)
          datatype bsgs_res = ExactOrd of IntInf.int | MultInWin of IntInf.int | NotFound
          datatype baby_build = EarlyOrd of IntInf.int | BabyPairs of (t * int) list
          fun bsgsExponent (g : t, lo : IntInf.int, hi : IntInf.int) : bsgs_res =
            let
              val span = IntInf.+ (IntInf.- (hi, lo), oneI)
              val step = IntInf.max (oneI, IntInf.+ (#1 (MathBits.sqrtInt span), oneI))
              val stepInt = IntInf.toInt step
              fun buildBaby (j, cur, acc) =
                if j >= stepInt then BabyPairs acc
                else if j > 0 andalso cur = idF then EarlyOrd (IntInf.fromInt j)
                else buildBaby (j + 1, mulForm (cur, g), (cur, j) :: acc)
            in
              case buildBaby (0, idF, []) of
                EarlyOrd exactOrd => ExactOrd exactOrd
              | BabyPairs pairs =>
                  let
                    val babySorted =
                      let
                        fun sort [] = []
                          | sort [x] = [x]
                          | sort xs =
                              let
                                fun split ([], l, r) = (l, r)
                                  | split ([a], l, r) = (a :: l, r)
                                  | split (a :: b :: rest, l, r) = split (rest, a :: l, b :: r)
                                fun merge ([], ys) = ys
                                  | merge (xs, []) = xs
                                  | merge (x :: xs', y :: ys') =
                                      case formCompare (#1 x, #1 y) of
                                        GREATER => y :: merge (x :: xs', ys')
                                      | EQUAL =>
                                          if #2 x <= #2 y then x :: merge (xs', ys')
                                          else y :: merge (xs', ys')
                                      | LESS => x :: merge (xs', y :: ys')
                                val (l, r) = split (xs, [], [])
                              in
                                merge (sort l, sort r)
                              end
                      in
                        Vector.fromList (sort pairs)
                      end
                    fun bsearch (l, r, key) =
                      if l > r then NONE
                      else
                        let
                          val mid = l + (r - l) div 2
                          val (f, j) = Vector.sub (babySorted, mid)
                        in
                          case formCompare (key, f) of
                            LESS => bsearch (l, mid - 1, key)
                          | GREATER => bsearch (mid + 1, r, key)
                          | EQUAL => SOME j
                        end
                    val nVec = Vector.length babySorted
                    val gStep = powWith mulForm (g, step)
                    val gCur0 = powWith mulForm (g, lo)
                    fun giant (k, cur) =
                      let
                        val eBase = IntInf.+ (lo, IntInf.* (IntInf.fromInt k, step))
                      in
                        if IntInf.> (eBase, IntInf.+ (hi, step)) then NotFound
                        else
                          case bsearch (0, nVec - 1, cur) of
                            SOME j =>
                              let
                                val cand = IntInf.- (eBase, IntInf.fromInt j)
                              in
                                if IntInf.>= (cand, lo) andalso IntInf.<= (cand, hi) andalso powWith mulForm (g, cand) = idF then
                                  MultInWin cand
                                else giant (k + 1, mulForm (cur, gStep))
                              end
                          | NONE => giant (k + 1, mulForm (cur, gStep))
                      end
                  in
                    giant (0, gCur0)
                  end
            end
          fun exactOrder (g : t, mult : IntInf.int) : IntInf.int =
            let
              val {factors, ...} = FactorInt.factorInt mult
              fun reduce (ord, []) = ord
                | reduce (ord, (p, _) :: rest) =
                    let
                      fun divOut cur =
                        let
                          val (q, r) = IntInf.quotRem (cur, p)
                        in
                          if r = zeroI andalso powWith mulForm (g, q) = idF then divOut q
                          else cur
                        end
                    in
                      reduce (divOut ord, rest)
                    end
            in
              reduce (mult, factors)
            end
          fun multiplesInWindow (step : IntInf.int, lo : IntInf.int, hi : IntInf.int) : IntInf.int list =
            let
              val first = IntInf.* (IntInf.quot (IntInf.+ (lo, IntInf.- (step, oneI)), step), step)
              fun collect (cur, acc) =
                if IntInf.> (cur, hi) then List.rev acc
                else collect (IntInf.+ (cur, step), cur :: acc)
            in
              collect (first, [])
            end
          fun mergeFormsUnique (xs : t list, ys : t list) : t list =
            case (xs, ys) of
              ([], _) => ys
            | (_, []) => xs
            | (x :: xs', y :: ys') =>
                case formCompare (x, y) of
                  LESS => x :: mergeFormsUnique (xs', ys)
                | GREATER => y :: mergeFormsUnique (xs, ys')
                | EQUAL => x :: mergeFormsUnique (xs', ys')
          fun formInSorted (v : t vector, key : t) : bool =
            let
              fun bs (l, r) =
                if l > r then false
                else
                  let
                    val mid = l + (r - l) div 2
                  in
                    case formCompare (key, Vector.sub (v, mid)) of
                      LESS => bs (l, mid - 1)
                    | GREATER => bs (mid + 1, r)
                    | EQUAL => true
                  end
            in
              bs (0, Vector.length v - 1)
            end
          (* Expand subgroup H by cosets of g if total size <= maxSub; returns exact subgroup or unchanged H. *)
          fun expandSubgroup (subList : t list, subSize : int, g : t, maxSub : int) : t list * int =
            let
              val subVec = Vector.fromList subList
            in
              if formInSorted (subVec, g) then (subList, subSize)
              else
                let
                  fun cosets (curG, accList, accSize) =
                    if formInSorted (subVec, curG) then (accList, accSize)
                    else if accSize + subSize > maxSub then (subList, subSize)
                    else
                      let
                        val coset = sortForms (List.map (fn f => mulForm (f, curG)) subList)
                        val merged = mergeFormsUnique (accList, coset)
                      in
                        cosets (mulForm (curG, g), merged, accSize + subSize)
                      end
                in
                  cosets (g, subList, subSize)
                end
            end
          fun solveWithGens (pNext, curMod, lo, hi, tries, gensRev) =
            if tries > 18 then
              (* Non-cyclic fallback: compute exact subgroup order from collected generators *)
              let
                val maxSub = 50000
                fun buildSub ([], sList, sSize) = (sList, sSize)
                  | buildSub (g :: gs, sList, sSize) =
                      if sSize >= maxSub then (sList, sSize)
                      else
                        let
                          val (sList', sSize') = expandSubgroup (sList, sSize, g, maxSub)
                        in
                          buildSub (gs, sList', sSize')
                        end
                val (_, subOrd) = buildSub (List.rev gensRev, [idF], 1)
                val combMod = FactorInt.lcm (curMod, IntInf.fromInt subOrd)
              in
                case multiplesInWindow (combMod, lo, hi) of
                  [ans] => ans
                | _ => MathError.raiseError (MathError.Budget, "Qfb.classNo", "class number search failed to converge")
              end
            else
              let
                val (g, pAfter) = nextGen pNext
              in
                case bsgsExponent (g, lo, hi) of
                  NotFound =>
                    let
                      val lo2 = IntInf.max (oneI, IntInf.quot (lo, twoI))
                      val hi2 = IntInf.* (hi, twoI)
                    in
                      solveWithGens (pAfter, curMod, lo2, hi2, tries + 1, g :: gensRev)
                    end
                | ExactOrd ordG =>
                    let
                      val nextMod = FactorInt.lcm (curMod, ordG)
                      val cands = multiplesInWindow (nextMod, lo, hi)
                    in
                      case cands of
                        [ans] => ans
                      | [] =>
                          solveWithGens (pAfter, nextMod, IntInf.max (oneI, IntInf.quot (lo, twoI)),
                                         IntInf.* (hi, twoI), tries + 1, g :: gensRev)
                      | _ => solveWithGens (pAfter, nextMod, lo, hi, tries + 1, g :: gensRev)
                    end
                | MultInWin e =>
                    let
                      val ordG = exactOrder (g, e)
                      val nextMod = FactorInt.lcm (curMod, ordG)
                      val cands = multiplesInWindow (nextMod, lo, hi)
                    in
                      case cands of
                        [ans] => ans
                      | [] =>
                          solveWithGens (pAfter, nextMod, IntInf.max (oneI, IntInf.quot (lo, twoI)),
                                         IntInf.* (hi, twoI), tries + 1, g :: gensRev)
                      | _ => solveWithGens (pAfter, nextMod, lo, hi, tries + 1, g :: gensRev)
                    end
              end
        in
          case multiplesInWindow (genusMod, lBound0, uBound0) of
            [ans] => ans
          | _ => solveWithGens (twoI, genusMod, lBound0, uBound0, 0, [])
        end

    fun countPosSmall (d : IntInf.int) : IntInf.int =
      let
        val sD = #1 (MathBits.sqrtInt d)
        val bStart = if IntInf.andb (d, oneI) = zeroI then twoI else oneI
        fun collectForms (b, acc) =
          if IntInf.> (b, sD) then acc
          else
            let
              val num = IntInf.- (d, IntInf.* (b, b))
              val (q4, r4) = IntInf.quotRem (num, fourI)
              val acc' =
                if r4 <> zeroI then acc
                else
                  let
                    val minA = IntInf.quot (IntInf.- (sD, b), twoI)
                    val maxA = IntInf.min (sD, IntInf.quot (IntInf.+ (sD, b), twoI))
                    val ds = FactorInt.divisors q4
                    fun addForDiv (aPos, lst) =
                      if IntInf.<= (aPos, minA) orelse IntInf.> (aPos, maxA) then lst
                      else
                        let
                          val cPos = IntInf.quot (q4, aPos)
                          val g = FactorInt.gcd (aPos, FactorInt.gcd (b, cPos))
                        in
                          if g <> oneI then lst
                          else
                            let
                              val f1 = Form {a = aPos, b = b, c = IntInf.~ cPos, d = d}
                              val f2 = Form {a = IntInf.~ aPos, b = b, c = cPos, d = d}
                            in
                              f1 :: f2 :: lst
                            end
                        end
                  in
                    Vector.foldl addForDiv acc ds
                  end
            in
              collectForms (IntInf.+ (b, twoI), acc')
            end
        val allForms = Vector.fromList (sortForms (collectForms (bStart, [])))
        val nForms = Vector.length allForms
        val visited = Array.array (nForms, false)
        fun indexOf form =
          let
            fun bsearch (lo, hi) =
              if lo > hi then ~1
              else
                let
                  val mid = lo + (hi - lo) div 2
                in
                  case formCompare (form, Vector.sub (allForms, mid)) of
                    LESS => bsearch (lo, mid - 1)
                  | GREATER => bsearch (mid + 1, hi)
                  | EQUAL => mid
                end
          in
            bsearch (0, nForms - 1)
          end
        fun markCycle (startForm : t) : unit =
          let
            fun walk cur =
              let
                val idx = indexOf cur
              in
                if idx < 0 orelse Array.sub (visited, idx) then ()
                else
                  (Array.update (visited, idx, true);
                   walk (#1 (rhoStepSl2 (cur, sD))))
              end
          in
            walk startForm
          end
        fun countClasses (i, acc) =
          if i >= nForms then acc
          else if Array.sub (visited, i) then countClasses (i + 1, acc)
          else
            let
              val f as Form {a, b, c, d} = Vector.sub (allForms, i)
            in
              markCycle f;
              markCycle (Form {a = IntInf.~ a, b = b, c = IntInf.~ c, d = d});
              countClasses (i + 1, IntInf.+ (acc, oneI))
            end
      in
        countClasses (0, zeroI)
      end

    fun classNoPosLarge (d : IntInf.int) : IntInf.int =
      let
        val (d0, f) = ArithFn.coreDisc d
        val sD = #1 (MathBits.sqrtInt d)
        val startForm = red (principalForm d)
        val wp = 96
        val sqrtDBall = RealBall.sqrt wp (RealBall.fromIntInf d)
        val Form {a = a0, b = b0, c = c0, ...} = startForm
        val negStart = Form {a = IntInf.~ a0, b = b0, c = IntInf.~ c0, d = d}
        val cap = #maxIters MathBudget.default
        fun walkCycle (cur as Form {a, b, ...}, regAcc, steps) =
          if steps > cap then
            MathError.raiseError (MathError.Budget, "Qfb.classNo", "principal cycle exceeded budget")
          else if steps > 0 andalso (cur = startForm orelse cur = negStart) then regAcc
          else
            let
              val stepEps =
                RealBall.divide wp
                  (RealBall.add wp (RealBall.fromIntInf b, sqrtDBall),
                   RealBall.fromIntInf (IntInf.* (twoI, IntInf.abs a)))
              val regNext = RealBall.add wp (regAcc, RealElem.ln wp stepEps)
              val (nxt, _) = rhoStepSl2 (cur, sD)
            in
              walkCycle (nxt, regNext, steps + 1)
            end
        val trueReg = walkCycle (startForm, RealBall.zero, 0)
        val l1 = l1PosExact d0
        val {factors = fFacs, ...} = FactorInt.factorInt f
        val fProd =
          List.foldl
            (fn ((p, _), acc) =>
              let
                val pf = Real.fromInt (IntInf.toInt p)
              in
                acc * (1.0 - Real.fromInt (ArithFn.kronecker (d0, p)) / pf)
              end)
            1.0 fFacs
        val sqrtDReal = Real.fromLargeInt (IntInf.toLarge d)
        val regReal = RealBall.toReal trueReg
        val hApprox = (Math.sqrt sqrtDReal / (2.0 * regReal)) * l1 * fProd
      in
        IntInf.max (oneI, IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST hApprox))
      end
  in
    fun classNo (d : IntInf.int) : IntInf.int =
      let
        val m4 = IntInf.mod (d, fourI)
      in
        if d = zeroI orelse (m4 <> zeroI andalso m4 <> oneI) orelse Option.isSome (MathBits.isSquare d) then
          MathError.raiseError (MathError.Domain, "Qfb.classNo", "invalid non-square discriminant")
        else if IntInf.< (d, zeroI) then
          if IntInf.<= (IntInf.abs d, IntInf.fromInt 20000) then countNegSmall d
          else
            let
              val (d0, f) = ArithFn.coreDisc d
              val h0 = classNoNegFund d0
            in
              if f = oneI then h0
              else
                let
                  val {factors = fFacs, ...} = FactorInt.factorInt f
                  val scaleQ =
                    List.foldl
                      (fn ((p, _), acc) =>
                        let
                          val k = IntInf.fromInt (ArithFn.kronecker (d0, p))
                        in
                          Rational.* (acc, Rational.make (IntInf.- (p, k), p))
                        end)
                      (Rational.make (IntInf.* (f, wNeg d), wNeg d0))
                      fFacs
                in
                  Rational.num (Rational.* (Rational.fromIntInf h0, scaleQ))
                end
            end
        else
          if IntInf.<= (d, IntInf.fromInt 50000) then countPosSmall d
          else classNoPosLarge d
      end
  end

  fun hurwitzClassNo (n : IntInf.int) : Rational.t =
    if IntInf.< (n, zeroI) then
      MathError.raiseError (MathError.Domain, "Qfb.hurwitzClassNo", "n must be >= 0")
    else if n = zeroI then Rational.make (IntInf.fromInt ~1, IntInf.fromInt 12)
    else
      let
        val m4 = IntInf.toInt (IntInf.mod (n, fourI))
      in
        if m4 = 1 orelse m4 = 2 then Rational.zero
        else
          let
            val {factors = nFacs, ...} = FactorInt.factorInt n
            val sqFactors =
              List.foldl
                (fn ((p, e), fList) =>
                  let
                    val maxK = e div 2
                    fun expand (fCur, acc) =
                      let
                        fun mulP (k, pPow, out) =
                          if k > maxK then out
                          else mulP (k + 1, IntInf.* (pPow, p), IntInf.* (fCur, pPow) :: out)
                      in
                        mulP (0, oneI, acc)
                      end
                  in
                    List.foldl expand [] fList
                  end)
                [oneI] nFacs
            fun termForF (f, acc) =
              let
                val d = IntInf.~ (IntInf.quot (n, IntInf.* (f, f)))
                val dm4 = IntInf.mod (d, fourI)
              in
                if dm4 <> zeroI andalso dm4 <> oneI then acc
                else
                  let
                    val h = classNo d
                    val term =
                      if d = IntInf.fromInt ~3 then Rational.make (h, threeI)
                      else if d = IntInf.fromInt ~4 then Rational.make (h, twoI)
                      else Rational.fromIntInf h
                  in
                    Rational.+ (acc, term)
                  end
              end
          in
            List.foldl termForF Rational.zero sqFactors
          end
      end

  (* ---- Cornacchia and Diophantine representation solving ---- *)

  local
    fun cornacchiaTarget (d : IntInf.int, target : IntInf.int) : (IntInf.int * IntInf.int) option =
      if IntInf.<= (d, zeroI) then
        MathError.raiseError (MathError.Domain, "Qfb.cornacchia", "d must be > 0")
      else if IntInf.<= (target, zeroI) then NONE
      else
        let
          val sqrts = allSqrtsMod (IntInf.~ d, target)
          val bound = #1 (MathBits.sqrtInt target)
          fun euclidStop (r0, r1) =
            if IntInf.<= (r0, bound) then r0
            else if r1 = zeroI then r0
            else euclidStop (r1, IntInf.rem (r0, r1))
          fun tryRoots [] = NONE
            | tryRoots (r :: rest) =
                if IntInf.> (r, IntInf.quot (target, twoI)) andalso target <> oneI then tryRoots rest
                else
                  let
                    val x = euclidStop (target, r)
                    val rem = IntInf.- (target, IntInf.* (x, x))
                    val (y2, modR) = IntInf.quotRem (rem, d)
                  in
                    if modR = zeroI andalso IntInf.> (y2, zeroI) then
                      case MathBits.isSquare y2 of
                        SOME y =>
                          if IntInf.> (x, zeroI) andalso IntInf.> (y, zeroI) andalso FactorInt.gcd (x, y) = oneI then
                            SOME (x, y)
                          else tryRoots rest
                      | NONE => tryRoots rest
                    else tryRoots rest
                  end
        in
          tryRoots sqrts
        end
  in
    fun cornacchia (d : IntInf.int, n : IntInf.int) : (IntInf.int * IntInf.int) option =
      cornacchiaTarget (d, n)

    fun cornacchia4 (d : IntInf.int, n : IntInf.int) : (IntInf.int * IntInf.int) option =
      cornacchiaTarget (d, IntInf.* (fourI, n))
  end

  fun solve (q as Form {a, b, c, d} : t, n : IntInf.int, allFlag : bool) : (IntInf.int * IntInf.int) list =
    if n = zeroI then []
    else
      let
        val content = FactorInt.gcd (a, FactorInt.gcd (b, c))
      in
        if IntInf.rem (n, content) <> zeroI then []
        else
          let
            val qPrim =
              if content = oneI then q
              else make (IntInf.quot (a, content), IntInf.quot (b, content), IntInf.quot (c, content))
            val nPrim = IntInf.quot (n, content)
            val Form {a = aP, d = dP, ...} = qPrim
          in
            if IntInf.< (dP, zeroI) andalso ((IntInf.> (aP, zeroI) andalso IntInf.< (nPrim, zeroI))
                                            orelse (IntInf.< (aP, zeroI) andalso IntInf.> (nPrim, zeroI))) then
              []
            else
              let
                val (qWork, nWork) =
                  if IntInf.< (dP, zeroI) andalso IntInf.< (aP, zeroI) then
                    (Form {a = IntInf.~ aP, b = IntInf.~ (#2 (coeffs qPrim)), c = IntInf.~ (#3 (coeffs qPrim)), d = dP},
                     IntInf.~ nPrim)
                  else (qPrim, nPrim)
                val absN = IntInf.abs nWork
                val twoAbsN = IntInf.* (twoI, absN)
                val fourAbsN = IntInf.* (fourI, absN)
                val rawRoots = allSqrtsMod (dP, fourAbsN)
                val bModList = dedupSorted (List.map (fn r => IntInf.mod (r, twoAbsN)) rawRoots)
                val (qRed, mQ) = redSl2 qWork
                val sD = if IntInf.> (dP, zeroI) then #1 (MathBits.sqrtInt dP) else zeroI
                val indefCycle =
                  if IntInf.< (dP, zeroI) then []
                  else
                    let
                      val cap = #maxIters MathBudget.default
                      fun walk (cur, mCur, acc, steps) =
                        if steps > cap then
                          MathError.raiseError (MathError.Budget, "Qfb.solve", "indefinite cycle exceeded budget")
                        else if steps > 0 andalso cur = qRed then List.rev acc
                        else
                          let
                            val (nxt, mStep) = rhoStepSl2 (cur, sD)
                          in
                            walk (nxt, sl2Mul (mCur, mStep), (cur, mCur) :: acc, steps + 1)
                          end
                    in
                      walk (qRed, sl2Id, [], 0)
                    end
                fun matchReduced (fRed : t) : sl2 option =
                  if IntInf.< (dP, zeroI) then
                    if fRed = qRed then SOME sl2Id else NONE
                  else
                    case List.find (fn (cf, _) => cf = fRed) indefCycle of
                      SOME (_, mCyc) => SOME mCyc
                    | NONE => NONE
                fun solveForB (bCand, acc) =
                  if (not allFlag) andalso (not (null acc)) then acc
                  else
                    let
                      val cCand = IntInf.quot (IntInf.- (IntInf.* (bCand, bCand), dP), IntInf.* (fourI, nWork))
                      val fB = Form {a = nWork, b = bCand, c = cCand, d = dP}
                      val (fRed, mF) = redSl2 fB
                    in
                      case matchReduced fRed of
                        NONE => acc
                      | SOME mCyc =>
                          let
                            val totalM = sl2Mul (mQ, sl2Mul (mCyc, sl2Inv mF))
                            val sol = (#u00 totalM, #u10 totalM)
                          in
                            sol :: acc
                          end
                    end
              in
                List.rev (List.foldl solveForB [] bModList)
              end
          end
      end

  (* ---- Magma H35 extensions: discriminants, equivalence, class group, genus, class polys ---- *)

  fun isFundamentalDiscriminant (d : IntInf.int) : bool =
    d <> oneI andalso ArithFn.isFundamental d

  fun conductor (d : IntInf.int) : IntInf.int =
    (validateDisc ("Qfb.conductor", d);
     #2 (ArithFn.coreDisc d))

  fun fundamentalDiscriminant (n : IntInf.int) : IntInf.int =
    if n = zeroI orelse Option.isSome (MathBits.isSquare n) then
      MathError.raiseError (MathError.Domain, "Qfb.fundamentalDiscriminant",
        "argument must be a nonzero non-square integer")
    else
      let
        val (c, _) = ArithFn.core n
      in
        if IntInf.mod (c, fourI) = oneI then c
        else IntInf.* (fourI, c)
      end

  fun equivalentTransform (q1 as Form {d = d1, ...} : t, q2 as Form {d = d2, ...} : t) : sl2 option =
    if d1 <> d2 then NONE
    else if IntInf.< (d1, zeroI) then
      if isPositiveDefinite q1 <> isPositiveDefinite q2 then NONE
      else
        let
          val (r1, m1) = redSl2 q1
          val (r2, m2) = redSl2 q2
        in
          if r1 = r2 then SOME (sl2Mul (m1, sl2Inv m2))
          else NONE
        end
    else
      let
        val (r1, m1) = redSl2 q1
        val (r2, m2) = redSl2 q2
        val sD = #1 (MathBits.sqrtInt d1)
        val cap = #maxIters MathBudget.default
        fun walk (cur, mCyc, steps) =
          if cur = r2 then SOME (sl2Mul (m1, sl2Mul (mCyc, sl2Inv m2)))
          else if steps > 0 andalso cur = r1 then NONE
          else if steps > cap then
            MathError.raiseError (MathError.Budget, "Qfb.equivalentTransform",
              "indefinite reduction cycle exceeded budget")
          else
            let val (nxt, mStep) = rhoStepSl2 (cur, sD) in
              walk (nxt, sl2Mul (mCyc, mStep), steps + 1)
            end
      in
        walk (r1, sl2Id, 0)
      end

  fun isEquivalent (q1 : t, q2 : t) : bool =
    Option.isSome (equivalentTransform (q1, q2))

  local
    fun formCmp (Form {a = a1, b = b1, c = c1, ...}, Form {a = a2, b = b2, c = c2, ...}) : order =
      case IntInf.compare (a1, a2) of
        EQUAL =>
          (case IntInf.compare (b1, b2) of
             EQUAL => IntInf.compare (c1, c2)
           | ord => ord)
      | ord => ord

    fun sortUniqueForms (xs : t list) : t list =
      let
        fun merge ([], ys) = ys
          | merge (xs, []) = xs
          | merge (x :: xs', y :: ys') =
              (case formCmp (x, y) of
                 LESS => x :: merge (xs', y :: ys')
               | GREATER => y :: merge (x :: xs', ys')
               | EQUAL => x :: merge (xs', ys'))
        fun msort [] = []
          | msort [x] = [x]
          | msort ys =
              let
                fun split ([], a, b) = (a, b)
                  | split ([x], a, b) = (x :: a, b)
                  | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
                val (l, r) = split (ys, [], [])
              in
                merge (msort l, msort r)
              end
      in
        msort xs
      end

    (* Canonical representative of the proper SL_2(Z)-equivalence class of q *)
    fun canonClassRep (q as Form {d, ...} : t) : t =
      let
        val r0 = red q
      in
        if IntInf.< (d, zeroI) then r0
        else
          let
            val sD = #1 (MathBits.sqrtInt d)
            val cap = #maxIters MathBudget.default
            fun walk (cur, best, steps) =
              if steps > 0 andalso cur = r0 then best
              else if steps > cap then
                MathError.raiseError (MathError.Budget, "Qfb.canonClassRep",
                  "indefinite reduction cycle exceeded budget")
              else
                let
                  val best' = if formCmp (cur, best) = LESS then cur else best
                  val (nxt, _) = rhoStepSl2 (cur, sD)
                in
                  walk (nxt, best', steps + 1)
                end
          in
            walk (r0, r0, 0)
          end
      end

    (* Purely functional AVL map keyed by canonical form *)
    datatype 'a fmap =
        FLeaf
      | FNode of int * t * 'a * 'a fmap * 'a fmap

    fun fmH FLeaf = 0
      | fmH (FNode (h, _, _, _, _)) = h

    fun fmMk (k, v, l, r) = FNode (1 + Int.max (fmH l, fmH r), k, v, l, r)

    fun fmRotR (FNode (_, k, v, FNode (_, lk, lv, ll, lr), r)) =
          fmMk (lk, lv, ll, fmMk (k, v, lr, r))
      | fmRotR t = t

    fun fmRotL (FNode (_, k, v, l, FNode (_, rk, rv, rl, rr))) =
          fmMk (rk, rv, fmMk (k, v, l, rl), rr)
      | fmRotL t = t

    fun fmBal (k, v, l, r) =
      let val hl = fmH l val hr = fmH r in
        if hl > hr + 1 then
          case l of
            FNode (_, _, _, ll, lr) =>
              if fmH ll >= fmH lr then fmRotR (fmMk (k, v, l, r))
              else fmRotR (fmMk (k, v, fmRotL l, r))
          | FLeaf => fmMk (k, v, l, r)
        else if hr > hl + 1 then
          case r of
            FNode (_, _, _, rl, rr) =>
              if fmH rr >= fmH rl then fmRotL (fmMk (k, v, l, r))
              else fmRotL (fmMk (k, v, l, fmRotR r))
          | FLeaf => fmMk (k, v, l, r)
        else fmMk (k, v, l, r)
      end

    fun fmLookup (FLeaf, _) = NONE
      | fmLookup (FNode (_, k, v, l, r), key) =
          (case formCmp (key, k) of
             EQUAL => SOME v
           | LESS => fmLookup (l, key)
           | GREATER => fmLookup (r, key))

    fun fmInsert (FLeaf, key, value) = FNode (1, key, value, FLeaf, FLeaf)
      | fmInsert (FNode (_, k, v, l, r), key, value) =
          (case formCmp (key, k) of
             EQUAL => fmMk (k, value, l, r)
           | LESS => fmBal (k, v, fmInsert (l, key, value), r)
           | GREATER => fmBal (k, v, l, fmInsert (r, key, value)))

    fun fmToList FLeaf acc = acc
      | fmToList (FNode (_, k, v, l, r)) acc = fmToList l ((k, v) :: fmToList r acc)

    fun mulC (f1 : t, f2 : t) : t = canonClassRep (comp (f1, f2))

    fun powC (f : t, e : IntInf.int) : t = canonClassRep (pow (f, e))

    fun reducedPrimFormsNeg (d : IntInf.int) : t list =
      let
        val n = IntInf.~ d
        val maxA = #1 (MathBits.sqrtInt (IntInf.quot (n, threeI)))
        val bStart = IntInf.andb (n, oneI)
        fun loopA (a, acc) =
          if IntInf.> (a, maxA) then List.rev acc
          else
            let
              val fourA = IntInf.* (fourI, a)
              fun loopB (b, bAcc) =
                if IntInf.> (b, a) then bAcc
                else
                  let
                    val (c, r) = IntInf.quotRem (IntInf.+ (IntInf.* (b, b), n), fourA)
                  in
                    if r <> zeroI orelse IntInf.< (c, a) then loopB (IntInf.+ (b, twoI), bAcc)
                    else if FactorInt.gcd (a, FactorInt.gcd (b, c)) <> oneI then
                      loopB (IntInf.+ (b, twoI), bAcc)
                    else if b = zeroI orelse b = a orelse a = c then
                      loopB (IntInf.+ (b, twoI), Form {a = a, b = b, c = c, d = d} :: bAcc)
                    else
                      loopB (IntInf.+ (b, twoI),
                        Form {a = a, b = b, c = c, d = d} ::
                        Form {a = a, b = IntInf.~ b, c = c, d = d} :: bAcc)
                  end
            in
              loopA (IntInf.+ (a, oneI), loopB (bStart, acc))
            end
      in
        loopA (oneI, [])
      end
  in
    fun classGroup (d : IntInf.int) : class_group_result =
      let
        val () = validateDisc ("Qfb.classGroup", d)
        val idC = canonClassRep (rawPrincipalForm d)
        val b0 = IntInf.andb (d, oneI)
        val negIdOpt =
          if IntInf.< (d, zeroI) then NONE
          else
            let
              val negId = canonClassRep (Form {a = IntInf.fromInt ~1, b = b0,
                                               c = IntInf.quot (IntInf.- (d, b0), fourI), d = d})
            in
              if negId = idC then NONE else SOME negId
            end
        val hBase = classNo d
        val hPlus =
          case negIdOpt of
            SOME _ => IntInf.* (twoI, hBase)
          | NONE => hBase
        val cap = #maxIters MathBudget.default
        val () =
          if IntInf.> (hPlus, IntInf.fromInt cap) then
            MathError.raiseError (MathError.Budget, "Qfb.classGroup",
              "class group order exceeds enumeration budget")
          else ()
      in
        if hPlus = oneI then
          {group = AbelianGroup.fromInvariants (0, []), generators = []}
        else
          let
            val hPlusInt = IntInf.toInt hPlus
            (* Add candidate generator g to subgroup map if not already contained *)
            fun tryAddGen (g : t, subMap : IntInf.int list fmap, subSize : int,
                           gensRev : t list, relsRev : IntInf.int list list) =
              if subSize >= hPlusInt then (subMap, subSize, gensRev, relsRev)
              else
                case fmLookup (subMap, g) of
                  SOME _ => (subMap, subSize, gensRev, relsRev)
                | NONE =>
                    let
                      fun findOrder (m : int, cur : t) =
                        case fmLookup (subMap, cur) of
                          SOME coords => (m, coords)
                        | NONE =>
                            if m > hPlusInt then
                              MathError.raiseError (MathError.Budget, "Qfb.classGroup",
                                "generator order exceeded class number")
                            else findOrder (m + 1, mulC (cur, g))
                      val (m, hitCoords) = findOrder (1, g)
                      (* Relation: -hitCoords[0]*g0 - ... - hitCoords[k-1]*g_{k-1} + m*g_k = 0 *)
                      val relRow = List.map IntInf.~ hitCoords @ [IntInf.fromInt m]
                      val curElems = fmToList subMap []
                      (* Update existing elements with trailing 0, and add cosets j = 1..m-1 *)
                      val baseMap =
                        List.foldl (fn ((f, cs), mp) => fmInsert (mp, f, cs @ [zeroI])) FLeaf curElems
                      fun addCosets (j, gPow, mp) =
                        if j >= m then mp
                        else
                          let
                            val jInf = IntInf.fromInt j
                            val mp' =
                              List.foldl (fn ((f, cs), mAcc) =>
                                fmInsert (mAcc, mulC (f, gPow), cs @ [jInf])) mp curElems
                          in
                            addCosets (j + 1, mulC (gPow, g), mp')
                          end
                      val newMap = addCosets (1, g, baseMap)
                    in
                      (newMap, subSize * m, g :: gensRev, relRow :: relsRev)
                    end

            val initMap = fmInsert (FLeaf, idC, [])
            val state0 =
              case negIdOpt of
                SOME negF => tryAddGen (negF, initMap, 1, [], [])
              | NONE => (initMap, 1, [], [])

            (* Scan prime forms in ascending order *)
            fun scanPrimes (pCur, st as (_, sz, _, _), steps) =
              if sz >= hPlusInt orelse steps > cap then st
              else
                let
                  val p = Prime.nextPrime pCur
                  val st' =
                    case primeForm (d, p) of
                      SOME pf => tryAddGen (canonClassRep pf, #1 st, #2 st, #3 st, #4 st)
                    | NONE => st
                in
                  scanPrimes (IntInf.+ (p, oneI), st', steps + 1)
                end

            val state1 = scanPrimes (twoI, state0, 0)
            val (_, finalSize, gensRev, relsRev) =
              if #2 state1 >= hPlusInt then state1
              else if IntInf.< (d, zeroI) then
                (* Fallback for high-conductor negative discriminants: scan all reduced primitive forms *)
                List.foldl (fn (f, st) => tryAddGen (f, #1 st, #2 st, #3 st, #4 st))
                  state1 (reducedPrimFormsNeg d)
              else state1
            val () =
              if finalSize <> hPlusInt then
                MathError.raiseError (MathError.Budget, "Qfb.classGroup",
                  "failed to generate full class group within prime search budget")
              else ()
            val gens = Vector.fromList (List.rev gensRev)
            val k = Vector.length gens
            val rels = List.rev relsRev
            val relMat =
              Vector.fromList (List.map (fn row =>
                let val len = List.length row in
                  Vector.fromList (row @ List.tabulate (k - len, fn _ => zeroI))
                end) rels)
            val {group = abGrp, lift, ...} = AbelianGroup.fromRelations (k, relMat)
            val invs = AbelianGroup.invariants abGrp
            val r = List.length invs
            val canonGens =
              List.tabulate (r, fn i =>
                let
                  val unitV = Vector.tabulate (r, fn j => if i = j then oneI else zeroI)
                  val elt = AbelianGroup.fromCoords (abGrp, unitV)
                  val exps = lift elt
                  fun buildProd (j, acc) =
                    if j >= k then acc
                    else
                      let val ej = Vector.sub (exps, j) in
                        if ej = zeroI then buildProd (j + 1, acc)
                        else buildProd (j + 1, mulC (acc, powC (Vector.sub (gens, j), ej)))
                      end
                in
                  buildProd (0, idC)
                end)
          in
            {group = abGrp, generators = canonGens}
          end
      end

    fun ambiguousForms (d : IntInf.int) : t list =
      let
        val () = validateDisc ("Qfb.ambiguousForms", d)
      in
        if IntInf.< (d, zeroI) then
          let
            val n = IntInf.~ d
            val divsN = FactorInt.divisors n
            (* Type 1: b = 0, 4*a*c = n, a <= c, gcd(a, c) = 1 *)
            val type1 =
              if IntInf.rem (n, fourI) <> zeroI then []
              else
                let
                  val m = IntInf.quot (n, fourI)
                  val divsM = FactorInt.divisors m
                in
                  Vector.foldl (fn (a, acc) =>
                    let val c = IntInf.quot (m, a) in
                      if IntInf.<= (a, c) andalso FactorInt.gcd (a, c) = oneI then
                        Form {a = a, b = zeroI, c = c, d = d} :: acc
                      else acc
                    end) [] divsM
                end
            (* Type 2: b = a, a*(4*c - a) = n, a <= c, gcd(a, c) = 1 *)
            val type2 =
              Vector.foldl (fn (a, acc) =>
                let
                  val q = IntInf.quot (n, a)
                  val (c, r) = IntInf.quotRem (IntInf.+ (q, a), fourI)
                in
                  if r = zeroI andalso IntInf.<= (a, c) andalso FactorInt.gcd (a, c) = oneI then
                    Form {a = a, b = a, c = c, d = d} :: acc
                  else acc
                end) [] divsN
            (* Type 3: a = c, 0 < b < a, (2a - b)(2a + b) = n, gcd(a, b) = 1 *)
            val type3 =
              Vector.foldl (fn (u, acc) =>
                let val v = IntInf.quot (n, u) in
                  if IntInf.>= (u, v) then acc
                  else
                    let
                      val (a, r1) = IntInf.quotRem (IntInf.+ (u, v), fourI)
                      val (b, r2) = IntInf.quotRem (IntInf.- (v, u), twoI)
                    in
                      if r1 = zeroI andalso r2 = zeroI andalso
                         IntInf.> (b, zeroI) andalso IntInf.< (b, a) andalso
                         FactorInt.gcd (a, b) = oneI then
                        Form {a = a, b = b, c = a, d = d} :: acc
                      else acc
                    end
                end) [] divsN
          in
            sortUniqueForms (type1 @ type2 @ type3)
          end
        else
          let
            val {group = abGrp, generators = gens} = classGroup d
            val invs = AbelianGroup.invariants abGrp
            val idC = canonClassRep (rawPrincipalForm d)
            val twoTorsGens =
              ListPair.foldr (fn (di, gi, acc) =>
                if IntInf.rem (di, twoI) = zeroI then
                  powC (gi, IntInf.quot (di, twoI)) :: acc
                else acc) [] (invs, gens)
            val allTwo =
              List.foldl (fn (g, cur) =>
                cur @ List.map (fn f => mulC (f, g)) cur) [idC] twoTorsGens
          in
            sortUniqueForms allTwo
          end
      end

    fun genusCharacters (q as Form {a, b, c, d} : t) : int list =
      if FactorInt.gcd (a, FactorInt.gcd (b, c)) <> oneI then
        MathError.raiseError (MathError.Domain, "Qfb.genusCharacters", "form must be primitive")
      else if IntInf.< (d, zeroI) andalso IntInf.< (a, zeroI) then
        MathError.raiseError (MathError.Domain, "Qfb.genusCharacters",
          "definite form must be positive definite")
      else
        let
          val {factors = dFacs, ...} = FactorInt.factorInt (IntInf.abs d)
          (* Deterministic CRT over primes dividing d to pick (x, y) with gcd(q(x, y), d) = 1 *)
          val initMod = Zn.make oneI
          val initPair = ((initMod, Zn.ofInt (initMod, zeroI)), (initMod, Zn.ofInt (initMod, zeroI)))
          val ((_, xRes), (_, yRes)) =
            List.foldl (fn ((p, _), (xEq, yEq)) =>
              let
                val (xp, yp) =
                  if IntInf.rem (a, p) <> zeroI then (oneI, zeroI)
                  else if IntInf.rem (c, p) <> zeroI then (zeroI, oneI)
                  else (oneI, oneI)
                val zp = Zn.make p
              in
                (Option.valOf (Zn.chinese (xEq, (zp, Zn.ofInt (zp, xp)))),
                 Option.valOf (Zn.chinese (yEq, (zp, Zn.ofInt (zp, yp)))))
              end) initPair dFacs
          val x = Zn.lift xRes
          val y = Zn.lift yRes
          val n = eval (q, x, y)
          val oddChars =
            List.mapPartial (fn (p, _) =>
              if p = twoI then NONE
              else SOME (ArithFn.kronecker (n, p))) dFacs
          val twoChars =
            if IntInf.rem (d, fourI) <> zeroI then []
            else
              let
                val m = IntInf.quot (d, fourI)
                val m8 = IntInf.toInt (IntInf.mod (m, eightI))
                val neg4 = IntInf.fromInt ~4
                val neg8 = IntInf.fromInt ~8
              in
                if m8 = 3 orelse m8 = 7 orelse m8 = 4 then [ArithFn.kronecker (neg4, n)]
                else if m8 = 2 then [ArithFn.kronecker (eightI, n)]
                else if m8 = 6 then [ArithFn.kronecker (neg8, n)]
                else if m8 = 0 then [ArithFn.kronecker (neg4, n), ArithFn.kronecker (eightI, n)]
                else []
              end
        in
          oddChars @ twoChars
        end

    fun representPrime (q as Form {a, b, c, d} : t, p : IntInf.int) : (IntInf.int * IntInf.int) option =
      if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
        MathError.raiseError (MathError.NotPrime, "Qfb.representPrime", "p must be prime")
      else if IntInf.< (d, zeroI) andalso IntInf.< (a, zeroI) then NONE
      else
        let
          val g = FactorInt.gcd (a, FactorInt.gcd (b, c))
        in
          if g <> oneI then
            if g <> p then NONE
            else
              let
                val qPrim = make (IntInf.quot (a, p), IntInf.quot (b, p), IntInf.quot (c, p))
                val idP = principalForm (disc qPrim)
              in
                case equivalentTransform (qPrim, idP) of
                  SOME m => SOME (#u00 m, #u10 m)
                | NONE => NONE
              end
          else
            (* Cornacchia fast path for principal form x^2 + c*y^2 when c > 0 *)
            let
              val fastOpt =
                if IntInf.< (d, zeroI) andalso a = oneI andalso b = zeroI andalso IntInf.> (c, zeroI) then
                  if p = c then SOME (zeroI, oneI)
                  else cornacchia (c, p)
                else NONE
            in
              case fastOpt of
                SOME xy => SOME xy
              | NONE =>
                  (case primeForm (d, p) of
                     NONE => NONE
                   | SOME pf =>
                       (case equivalentTransform (q, pf) of
                          SOME m => SOME (#u00 m, #u10 m)
                        | NONE =>
                            (case equivalentTransform (q, formInv pf) of
                               SOME m => SOME (#u00 m, #u10 m)
                             | NONE => NONE)))
            end
        end

    (* ---- Hilbert and Weber class polynomials via certified ComplexBall arithmetic ---- *)

    fun polyFromComplexRoots (prec : int, roots : ComplexBall.t list) : ComplexBall.t vector =
      let
        fun mulLin (r : ComplexBall.t, poly : ComplexBall.t vector) : ComplexBall.t vector =
          let
            val n = Vector.length poly
            val negR = ComplexBall.neg r
          in
            Vector.tabulate (n + 1, fn i =>
              let
                val low = if i < n then ComplexBall.mul prec (Vector.sub (poly, i), negR) else ComplexBall.zero
                val hi = if i > 0 then Vector.sub (poly, i - 1) else ComplexBall.zero
              in
                ComplexBall.add prec (low, hi)
              end)
          end
      in
        List.foldl mulLin (Vector.fromList [ComplexBall.one]) roots
      end

    fun certifyIntPoly (cs : ComplexBall.t vector) : IntInf.int vector option =
      let
        val n = Vector.length cs
        fun go (i, acc) =
          if i >= n then SOME (Vector.fromList (List.rev acc))
          else
            let
              val z = Vector.sub (cs, i)
              val re = ComplexBall.re z
              val im = ComplexBall.im z
            in
              if not (RealBall.containsZero im) then NONE
              else
                case RealBall.roundInt re of
                  NONE => NONE
                | SOME k =>
                    if RealBall.containsInt (re, k) then go (i + 1, k :: acc)
                    else NONE
            end
      in
        go (0, [])
      end

    fun formToTauBall (prec : int, a : IntInf.int, b : IntInf.int, d : IntInf.int) : ComplexBall.t =
      let
        val absD = RealBall.fromIntInf (IntInf.~ d)
        val sqrtAbsD = RealBall.sqrt prec absD
        val twoA = RealBall.fromIntInf (IntInf.* (twoI, a))
        val re = RealBall.divide prec (RealBall.fromIntInf (IntInf.~ b), twoA)
        val im = RealBall.divide prec (sqrtAbsD, twoA)
      in
        ComplexBall.rect (re, im)
      end

    fun normalizeFormMod6And48 (a0 : IntInf.int, b0 : IntInf.int, c0 : IntInf.int, bTarget : IntInf.int)
        : IntInf.int * IntInf.int * IntInf.int =
      let
        val sixI = IntInf.fromInt 6
        val twentyFourI = IntInf.fromInt 24
        fun tryPair (x, y) =
          let
            val xi = IntInf.fromInt x
            val yi = IntInf.fromInt y
          in
            if FactorInt.gcd (xi, yi) <> oneI then NONE
            else
              let
                val aNew = IntInf.+ (IntInf.* (a0, IntInf.* (xi, xi)),
                             IntInf.+ (IntInf.* (b0, IntInf.* (xi, yi)),
                                       IntInf.* (c0, IntInf.* (yi, yi))))
              in
                if FactorInt.gcd (aNew, sixI) = oneI then
                  let
                    val {u = gU, v = gV, ...} = FactorInt.gcdExt (xi, yi)
                    val u = IntInf.~ gV
                    val v = gU
                    val bNew =
                      IntInf.+ (IntInf.* (twoI, IntInf.* (a0, IntInf.* (xi, u))),
                        IntInf.+ (IntInf.* (b0, IntInf.+ (IntInf.* (xi, v), IntInf.* (yi, u))),
                                  IntInf.* (twoI, IntInf.* (c0, IntInf.* (yi, v)))))
                    val cNew =
                      IntInf.+ (IntInf.* (a0, IntInf.* (u, u)),
                        IntInf.+ (IntInf.* (b0, IntInf.* (u, v)),
                                  IntInf.* (c0, IntInf.* (v, v))))
                    val k = IntInf.mod (IntInf.* (IntInf.quot (IntInf.- (bTarget, bNew), twoI),
                                                  invMod (aNew, twentyFourI)), twentyFourI)
                    val cFin = IntInf.+ (cNew, IntInf.+ (IntInf.* (bNew, k), IntInf.* (aNew, IntInf.* (k, k))))
                    val bFin = IntInf.+ (bNew, IntInf.* (twoI, IntInf.* (aNew, k)))
                  in
                    SOME (aNew, bFin, cFin)
                  end
                else NONE
              end
          end
        fun searchY (x, y) =
          if y > 40 then NONE
          else
            case tryPair (x, y) of
              SOME res => SOME res
            | NONE =>
                if y > 0 then
                  (case tryPair (x, ~ y) of
                     SOME res => SOME res
                   | NONE => searchY (x, y + 1))
                else searchY (x, y + 1)
        fun searchX x =
          if x > 40 then NONE
          else
            case searchY (x, 0) of
              SOME res => SOME res
            | NONE => searchX (x + 1)
      in
        case tryPair (1, 0) of
          SOME res => res
        | NONE =>
            (case tryPair (0, 1) of
               SOME res => res
             | NONE =>
                 (case searchX 1 of
                    SOME res => res
                  | NONE =>
                      MathError.raiseError (MathError.Domain, "Qfb.weberClassPoly",
                        "failed to normalize form coprime to 6")))
      end

    fun hilbertClassPoly (d : IntInf.int) : IntInf.int vector =
      let
        val () = validateDisc ("Qfb.hilbertClassPoly", d)
        val () =
          if IntInf.>= (d, zeroI) then
            MathError.raiseError (MathError.Domain, "Qfb.hilbertClassPoly",
              "discriminant must be negative")
          else ()
        val forms = reducedPrimFormsNeg d
        val absDReal = Real.fromLargeInt (IntInf.toLarge (IntInf.~ d))
        val estBits =
          List.foldl (fn (Form {a, ...}, s) =>
            let val aR = Real.fromLargeInt (IntInf.toLarge a) in
              s + Real.ceil (4.6 * Math.sqrt absDReal / aR)
            end) 96 forms
        fun loop prec =
          let
            val roots =
              List.map (fn Form {a, b, ...} =>
                let
                  val tau = formToTauBall (prec, a, b, d)
                  val {g2, delta, ...} = SpecialBall.weierstrassInvariants prec tau
                  val g2Cube = ComplexBall.powInt prec (g2, threeI)
                in
                  ComplexBall.divide prec (ComplexBall.mul prec (ComplexBall.fromInt 1728, g2Cube), delta)
                end) forms
          in
            case certifyIntPoly (polyFromComplexRoots (prec, roots)) of
              SOME vec => vec
            | NONE =>
                if prec >= 8192 then
                  MathError.raiseError (MathError.Precision, "Qfb.hilbertClassPoly",
                    "precision limit exceeded certifying Hilbert class polynomial")
                else loop (prec * 2)
          end
      in
        loop (Int.max (96, estBits))
      end

    fun weberClassPoly (d : IntInf.int) : IntInf.int vector =
      let
        val () = validateDisc ("Qfb.weberClassPoly", d)
        val () =
          if IntInf.>= (d, zeroI) orelse IntInf.mod (d, eightI) <> oneI then
            MathError.raiseError (MathError.Domain, "Qfb.weberClassPoly",
              "Weber class polynomial requires negative discriminant D == 1 (mod 8)")
          else ()
        val useCube = (IntInf.rem (d, threeI) = zeroI)
        val forms = reducedPrimFormsNeg d
        val m32 = IntInf.fromInt 32
        val m48 = IntInf.fromInt 48
        fun findB0 t =
          if t >= 96 then threeI
          else
            let val tI = IntInf.fromInt t in
              if IntInf.rem (IntInf.- (IntInf.* (tI, tI), d), m32) = zeroI then tI
              else findB0 (t + 6)
            end
        val b0Weber = findB0 3
        val absDReal = Real.fromLargeInt (IntInf.toLarge (IntInf.~ d))
        val estBits =
          List.foldl (fn (Form {a, ...}, s) =>
            let val aR = Real.fromLargeInt (IntInf.toLarge a) in
              s + Real.ceil (1.5 * Math.sqrt absDReal / aR)
            end) 96 forms
        fun loop prec =
          let
            val roots =
              List.map (fn Form {a, b, c, ...} =>
                let
                  val (a', b', _) = normalizeFormMod6And48 (a, b, c, b0Weber)
                  val tau = formToTauBall (prec, a', b', d)
                  val w2 = SpecialBall.weber prec (2, tau)
                  val exp48 = IntInf.mod (IntInf.+ (IntInf.* (a', b0Weber), IntInf.fromInt 24), m48)
                  val zeta48 = ComplexElem.expPiI prec
                    (ComplexBall.fromRational prec (Rational.make (IntInf.* (twoI, exp48), m48)))
                  val root1 = ComplexBall.mul prec (zeta48, w2)
                in
                  if useCube then ComplexBall.powInt prec (root1, threeI) else root1
                end) forms
          in
            case certifyIntPoly (polyFromComplexRoots (prec, roots)) of
              SOME vec => vec
            | NONE =>
                if prec >= 8192 then
                  MathError.raiseError (MathError.Precision, "Qfb.weberClassPoly",
                    "precision limit exceeded certifying Weber class polynomial")
                else loop (prec * 2)
          end
      in
        loop (Int.max (96, estBits))
      end
  end
end
