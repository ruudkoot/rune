(* Specialized quadratic number field operations: discriminants, fundamental
   units, regulators, class groups via binary quadratic forms, Hilbert class
   fields, and ray class fields of quadratic fields.

   Implements: QUAD_FIELD *)

structure QuadField :> QUAD_FIELD =
struct
  (* ---- Types ---- *)

  datatype quad_elt = QuadElt of {disc : IntInf.int, a : IntInf.int, b : IntInf.int}

  type class_unit = {
    disc : IntInf.int,
    group : AbelianGroup.t,
    gens : Qfb.t list,
    regulator : RealBall.t,
    status : MathError.grh_status
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8

  fun lllCols (opts : {delta : Rational.t, removeDeps : bool}) (basisCols : IntMat.t) : IntMat.t =
    IntMat.transpose (Lattice.lll opts (IntMat.transpose basisCols))

  (* ---- Validation and integer helpers ---- *)

  fun checkValidDisc (oper : string, d : IntInf.int) : unit =
    let val m4 = IntInf.mod (d, fourI) in
      if d = zeroI orelse (m4 <> zeroI andalso m4 <> oneI) orelse Option.isSome (MathBits.isSquare d) then
        MathError.raiseError (MathError.Domain, oper,
          "discriminant must be a non-square integer congruent to 0 or 1 mod 4")
      else ()
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base : IntInf.int, k : int, acc : IntInf.int) : IntInf.int =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun bitLengthInf (n : IntInf.int) : int = MathBits.bitLength n

  fun sortForms (fs : Qfb.t list) : Qfb.t list =
    let
      fun cmp (q1 : Qfb.t, q2 : Qfb.t) : order =
        let
          val (a1, b1, c1) = Qfb.coeffs q1
          val (a2, b2, c2) = Qfb.coeffs q2
        in
          case IntInf.compare (a1, a2) of
            EQUAL =>
              (case IntInf.compare (b1, b2) of
                 EQUAL => IntInf.compare (c1, c2)
               | o2 => o2)
          | o1 => o1
        end
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
    in
      case fs of
        [] => []
      | [_] => fs
      | _ => let val (l, r) = split fs in merge (sortForms l, sortForms r) end
    end

  (* ---- Basic quadratic invariants: disc, poly, gen ---- *)

  fun disc (x : Rational.t) : IntInf.int =
    if Rational.isZero x then zeroI
    else
      let
        val prod = IntInf.* (Rational.num x, Rational.den x)
        val (c, _) = ArithFn.core prod
      in
        if IntInf.mod (c, fourI) = oneI then c else IntInf.* (fourI, c)
      end

  fun poly (d : IntInf.int) : IntPoly.t =
    let
      val () = checkValidDisc ("QuadField.poly", d)
      val b = IntInf.andb (d, oneI)
      val c = IntInf.quot (IntInf.- (b, d), fourI)
    in
      IntPoly.fromCoeffs (Vector.fromList [c, IntInf.~ b, oneI])
    end

  fun gen (d : IntInf.int) : quad_elt =
    let val () = checkValidDisc ("QuadField.gen", d) in
      QuadElt {disc = d, a = zeroI, b = oneI}
    end

  (* ---- Fundamental unit via continued fraction of (b0 + sqrt(d)) / 2 ---- *)

  fun fundamentalUnitCoords (d : IntInf.int) : {a : IntInf.int, b : IntInf.int, norm : int} =
    let
      val () = checkValidDisc ("QuadField.unit", d)
      val () =
        if IntInf.<= (d, zeroI) then
          MathError.raiseError (MathError.Domain, "QuadField.unit",
            "fundamental unit > 1 only exists for positive discriminant")
        else ()
      val sD = #1 (MathBits.sqrtInt d)
      val b0 = IntInf.andb (d, oneI)
      val p0 = b0
      val q0 = twoI
      val cap = #maxIters MathBudget.default * 100
      fun loop (k : int, pk : IntInf.int, qk : IntInf.int,
                pPrev : IntInf.int, qPrev : IntInf.int,
                pCur : IntInf.int, qCur : IntInf.int) =
        if k > cap then
          MathError.raiseError (MathError.Budget, "QuadField.unit",
            "continued fraction period exceeded budget")
        else
          let
            val ak = IntInf.quot (IntInf.+ (pk, sD), qk)
            val pNext = IntInf.- (IntInf.* (ak, qk), pk)
            val qNext = IntInf.quot (IntInf.- (d, IntInf.* (pNext, pNext)), qk)
            val pConv = IntInf.+ (IntInf.* (ak, pCur), pPrev)
            val qConv = IntInf.+ (IntInf.* (ak, qCur), qPrev)
          in
            if qNext = twoI then
              let
                val aCoeff = IntInf.- (pConv, IntInf.* (qConv, b0))
                val bCoeff = qConv
                val nm = if k mod 2 = 0 then ~1 else 1
              in
                {a = aCoeff, b = bCoeff, norm = nm}
              end
            else
              loop (k + 1, pNext, qNext, pCur, qCur, pConv, qConv)
          end
    in
      loop (0, p0, q0, zeroI, oneI, oneI, zeroI)
    end

  fun unit (d : IntInf.int) : quad_elt =
    let val {a, b, ...} = fundamentalUnitCoords d in
      QuadElt {disc = d, a = a, b = b}
    end

  fun unitNorm (d : IntInf.int) : int =
    let
      val () = checkValidDisc ("QuadField.unitNorm", d)
      val () =
        if IntInf.<= (d, zeroI) then
          MathError.raiseError (MathError.Domain, "QuadField.unitNorm",
            "discriminant must be positive")
        else ()
    in
      #norm (fundamentalUnitCoords d)
    end

  fun unitIndex (d : IntInf.int) : IntInf.int =
    let
      val () = checkValidDisc ("QuadField.unitIndex", d)
      val (d0, f) = ArithFn.coreDisc d
    in
      if f = oneI then oneI
      else if IntInf.< (d, zeroI) then
        if d0 = IntInf.fromInt ~3 then threeI
        else if d0 = IntInf.fromInt ~4 then twoI
        else oneI
      else
        (* Order of fundamental unit eps_0 of O_{d0} modulo f * O_{d0} in (O_{d0}/f O_{d0})^* / (Z/fZ)^* *)
        let
          val b0 = IntInf.andb (d0, oneI)
          val c0 = IntInf.quot (IntInf.- (b0, d0), fourI)
          val {a = aEps, b = bEps, ...} = fundamentalUnitCoords d0
          (* Multiply (x1 + y1*w) * (x2 + y2*w) mod f where w^2 = b0*w - c0 *)
          fun mulModF ((x1, y1), (x2, y2)) =
            let
              val x1x2 = IntInf.* (x1, x2)
              val y1y2 = IntInf.* (y1, y2)
              val cross = IntInf.+ (IntInf.* (x1, y2), IntInf.* (y1, x2))
              val rx = IntInf.mod (IntInf.- (x1x2, IntInf.* (c0, y1y2)), f)
              val ry = IntInf.mod (IntInf.+ (cross, IntInf.* (b0, y1y2)), f)
            in
              (rx, ry)
            end
          fun powModF (base, e : IntInf.int) =
            let
              fun go (b, k, acc) =
                if k <= zeroI then acc
                else
                  let
                    val acc' = if IntInf.andb (k, oneI) <> zeroI then mulModF (acc, b) else acc
                    val k' = IntInf.~>> (k, 0w1)
                    val b' = if k' <= zeroI then b else mulModF (b, b)
                  in
                    go (b', k', acc')
                  end
            in
              go (base, e, (oneI, zeroI))
            end
          val {factors = fFacs, ...} = FactorInt.factorInt f
          val psi = List.foldl (fn ((p, e), acc) =>
            let
              val k = IntInf.fromInt (ArithFn.kronecker (d0, p))
              val pEm1 = powInf (p, e - 1)
            in
              IntInf.* (acc, IntInf.* (pEm1, IntInf.- (p, k)))
            end) oneI fFacs
          val {factors = psiFacs, ...} = FactorInt.factorInt psi
          fun reduceOrder (ord, []) = ord
            | reduceOrder (ord, (p, _) :: rest) =
                let
                  fun divOut cur =
                    let val (q, r) = IntInf.quotRem (cur, p) in
                      if r = zeroI then
                        let val (_, y) = powModF ((IntInf.mod (aEps, f), IntInf.mod (bEps, f)), q) in
                          if y = zeroI then divOut q else cur
                        end
                      else cur
                    end
                in
                  reduceOrder (divOut ord, rest)
                end
        in
          reduceOrder (psi, psiFacs)
        end
    end

  fun regulator (prec : int) (d : IntInf.int) : RealBall.t =
    let
      val () = checkValidDisc ("QuadField.regulator", d)
      val () =
        if IntInf.<= (d, zeroI) then
          MathError.raiseError (MathError.Domain, "QuadField.regulator",
            "regulator is defined for positive discriminant")
        else ()
      val {a, b, ...} = fundamentalUnitCoords d
      val b0 = IntInf.andb (d, oneI)
      val t = IntInf.+ (IntInf.* (twoI, a), IntInf.* (b, b0))
      val wp = Int.max (prec + 64, bitLengthInf t + 64)
      val sqrtD = RealBall.sqrt wp (RealBall.fromIntInf d)
      val eps = RealBall.divide wp
        (RealBall.add wp (RealBall.fromIntInf t, RealBall.mul wp (RealBall.fromIntInf b, sqrtD)),
         RealBall.fromInt 2)
      val lnEps = RealElem.ln wp eps
    in
      RealBall.add prec (lnEps, RealBall.zero)
    end

  fun enumNegReduced (d : IntInf.int) : Qfb.t list =
    let
      val n = IntInf.~ d
      val maxA = #1 (MathBits.sqrtInt (IntInf.quot (n, threeI)))
      val bStart = IntInf.andb (n, oneI)
      fun loopA (a, acc) =
        if IntInf.> (a, maxA) then sortForms acc
        else
          let
            val fourA = IntInf.* (fourI, a)
            fun loopB (b, bAcc) =
              if IntInf.> (b, a) then bAcc
              else
                let val (c, r) = IntInf.quotRem (IntInf.+ (IntInf.* (b, b), n), fourA) in
                  if r <> zeroI orelse IntInf.< (c, a) then loopB (IntInf.+ (b, twoI), bAcc)
                  else
                    let val g = FactorInt.gcd (a, FactorInt.gcd (b, c)) in
                      if g <> oneI then loopB (IntInf.+ (b, twoI), bAcc)
                      else
                        let
                          val f1 = Qfb.make (a, b, c)
                          val bAcc1 = f1 :: bAcc
                          val bAcc2 =
                            if b = zeroI orelse b = a orelse a = c then bAcc1
                            else Qfb.make (a, IntInf.~ b, c) :: bAcc1
                        in
                          loopB (IntInf.+ (b, twoI), bAcc2)
                        end
                    end
                end
          in
            loopA (IntInf.+ (a, oneI), loopB (bStart, acc))
          end
    in
      loopA (oneI, [])
    end

  (* ---- Class group structure via Qfb: classUnit ---- *)

  local
    fun indefCycleCanon (q : Qfb.t) : Qfb.t =
      let
        val d = Qfb.disc q
        val sD = #1 (MathBits.sqrtInt d)
        val q0 = Qfb.red q
        fun stepRho (f : Qfb.t) : Qfb.t =
          let
            val (a, b, c) = Qfb.coeffs f
            val cAbs = IntInf.abs c
            val delta =
              if IntInf.> (cAbs, sD) then
                let
                  val twoC = IntInf.* (twoI, c)
                  val q = IntInf.quot (b, twoC)
                  val rem = IntInf.abs (IntInf.rem (b, twoC))
                in
                  if IntInf.> (IntInf.* (twoI, rem), IntInf.abs twoC) then
                    if (IntInf.>= (b, zeroI)) = (IntInf.> (twoC, zeroI)) then IntInf.+ (q, oneI)
                    else IntInf.- (q, oneI)
                  else q
                end
              else
                let val k = IntInf.div (IntInf.+ (sD, b), IntInf.* (twoI, cAbs)) in
                  if IntInf.> (c, zeroI) then k else IntInf.~ k
                end
            val a' = c
            val b' = IntInf.+ (IntInf.~ b, IntInf.* (twoI, IntInf.* (c, delta)))
            val c' = IntInf.+ (IntInf.- (a, IntInf.* (b, delta)), IntInf.* (c, IntInf.* (delta, delta)))
          in
            Qfb.make (a', b', c')
          end
        fun cmpQ (q1 : Qfb.t, q2 : Qfb.t) : order =
          let
            val (a1, b1, c1) = Qfb.coeffs q1
            val (a2, b2, c2) = Qfb.coeffs q2
          in
            case IntInf.compare (a1, a2) of
              EQUAL =>
                (case IntInf.compare (b1, b2) of
                   EQUAL => IntInf.compare (c1, c2)
                 | o2 => o2)
            | o1 => o1
          end
        val (a0, b0, c0) = Qfb.coeffs q0
        val negQ0 = Qfb.make (IntInf.~ a0, b0, IntInf.~ c0)
        fun minCycle (start : Qfb.t) : Qfb.t * bool =
          let
            fun walk (cur, best, steps, seenNeg) =
              if steps > 0 andalso cur = start then (best, seenNeg)
              else
                let
                  val best' = if cmpQ (cur, best) = LESS then cur else best
                  val seenNeg' = seenNeg orelse cur = negQ0
                in
                  walk (stepRho cur, best', steps + 1, seenNeg')
                end
          in
            walk (start, start, 0, false)
          end
        val (m1, seenNeg) = minCycle q0
      in
        if seenNeg then m1
        else
          let val (m2, _) = minCycle negQ0 in
            if cmpQ (m1, m2) = LESS then m1 else m2
          end
      end

    fun canonForm (d : IntInf.int, q : Qfb.t) : Qfb.t =
      if IntInf.< (d, zeroI) then Qfb.red q
      else indefCycleCanon q
  in
    fun classUnit (prec : int) (d : IntInf.int) : class_unit =
      let
        val () = checkValidDisc ("QuadField.classUnit", d)
        val regBall = if IntInf.< (d, zeroI) then RealBall.one else regulator prec d
        val h = Qfb.classNo d
      in
        if h = oneI then
          {
            disc = d,
            group = AbelianGroup.fromInvariants (0, []),
            gens = [],
            regulator = regBall,
            status = MathError.Unconditional
          }
        else
          let
            val (_, fCond) = ArithFn.coreDisc d
            val b0 = IntInf.andb (d, oneI)
            val idForm = canonForm (d, Qfb.make (oneI, b0, IntInf.quot (IntInf.- (b0, d), fourI)))
            val lParam =
              if IntInf.< (d, zeroI) then
                #1 (MathBits.sqrtInt (#1 (MathBits.sqrtInt (IntInf.quot (IntInf.abs d, fourI)))))
              else oneI
            fun mulC (x : Qfb.t, y : Qfb.t) : Qfb.t =
              if IntInf.< (d, zeroI) then Qfb.nucomp (x, y, lParam)
              else canonForm (d, Qfb.comp (x, y))
            fun powC (q : Qfb.t, e : IntInf.int) : Qfb.t =
              if e = zeroI then idForm
              else
                let
                  fun go (base, exp, acc) =
                    if exp <= zeroI then acc
                    else
                      let
                        val acc' = if IntInf.andb (exp, oneI) <> zeroI then mulC (acc, base) else acc
                        val exp' = IntInf.~>> (exp, 0w1)
                        val base' = if exp' <= zeroI then base else mulC (base, base)
                      in
                        go (base', exp', acc')
                      end
                in
                  go (q, e, idForm)
                end
            val {factors = hFacs, ...} = FactorInt.factorInt h
            fun sylowForPrime (ell : IntInf.int, eExp : int) : (IntInf.int list * Qfb.t list) =
              let
                val sylowOrd = powInf (ell, eExp)
                val cofactor = IntInf.quot (h, sylowOrd)
                fun sylowStruct (curGens : Qfb.t list,
                                 curElems : (Qfb.t * IntInf.int vector) list,
                                 relCols : IntInf.int vector list,
                                 pNext : IntInf.int) : IntInf.int list * Qfb.t list =
                  if IntInf.fromInt (List.length curElems) >= sylowOrd then
                    let
                      val kGen = List.length curGens
                      val relMat = IntMat.fromCols (Vector.fromList relCols)
                      val {u = snfU, d = snfD, ...} = IntMat.snfWithTransforms relMat
                      val uInv =
                        case RatMat.invOpt (RatMat.fromIntMat snfU) of
                          SOME invR =>
                            let val (nm, dn) = RatMat.clearDenom invR in
                              if dn = oneI then nm
                              else IntMat.tabulate (kGen, kGen, fn (i, j) => IntInf.quot (IntMat.sub (nm, i, j), dn))
                            end
                        | NONE => IntMat.identity kGen
                      val keptPairs =
                        let
                          fun collect (i, acc) =
                            if i >= kGen then List.rev acc
                            else
                              let val di = Vector.sub (snfD, i) in
                                if IntInf.> (di, oneI) then collect (i + 1, (i, di) :: acc)
                                else collect (i + 1, acc)
                              end
                        in
                          collect (0, [])
                        end
                      val keptIdx = Vector.fromList (List.map #1 keptPairs)
                      val cycS = List.map #2 keptPairs
                      val gensVec = Vector.fromList curGens
                      val sylowExp = if List.null cycS then sylowOrd else List.last cycS
                      val gensOut = List.tabulate (List.length cycS, fn cIdx =>
                        let
                          val colIdx = Vector.sub (keptIdx, cIdx)
                          fun mulRow (i, acc) =
                            if i >= kGen then acc
                            else
                              let val ex = IntInf.mod (IntMat.sub (uInv, i, colIdx), sylowExp) in
                                if ex = zeroI then mulRow (i + 1, acc)
                                else mulRow (i + 1, mulC (acc, powC (Vector.sub (gensVec, i), ex)))
                              end
                        in
                          mulRow (0, idForm)
                        end)
                    in
                      (cycS, gensOut)
                    end
                  else
                    let
                      fun nextPrimeCand pCur =
                        if IntInf.rem (fCond, pCur) = zeroI then
                          nextPrimeCand (Prime.nextPrime (IntInf.+ (pCur, oneI)))
                        else
                          case Qfb.primeForm (d, pCur) of
                            NONE => nextPrimeCand (Prime.nextPrime (IntInf.+ (pCur, oneI)))
                          | SOME pf =>
                              let val g = canonForm (d, powC (canonForm (d, pf), cofactor)) in
                                if g = idForm then nextPrimeCand (Prime.nextPrime (IntInf.+ (pCur, oneI)))
                                else (g, Prime.nextPrime (IntInf.+ (pCur, oneI)))
                              end
                      val (gNew, pAfter) = nextPrimeCand pNext
                      fun findHit (m : int, gPow : Qfb.t) : (int * IntInf.int vector) =
                        case List.find (fn (f, _) => f = gPow) curElems of
                          SOME (_, vec) => (m, vec)
                        | NONE => findHit (m + 1, mulC (gPow, gNew))
                      val (ordRel, hitVec) = findHit (1, gNew)
                    in
                      if ordRel = 1 then
                        sylowStruct (curGens, curElems, relCols, pAfter)
                      else
                        let
                          val kOld = List.length curGens
                          val newGens = curGens @ [gNew]
                          val paddedRels = List.map (fn v =>
                            Vector.tabulate (kOld + 1, fn i =>
                              if i < kOld then Vector.sub (v, i) else zeroI)) relCols
                          val newCol = Vector.tabulate (kOld + 1, fn i =>
                            if i < kOld then IntInf.~ (Vector.sub (hitVec, i))
                            else IntInf.fromInt ordRel)
                          val nextRels = newCol :: paddedRels
                          fun expandElems (r, gR, acc) =
                            if r >= ordRel then acc
                            else
                              let
                                val shifted = List.map (fn (f, v) =>
                                  (mulC (f, gR), Vector.tabulate (kOld + 1, fn i =>
                                    if i < kOld then Vector.sub (v, i) else IntInf.fromInt r))) curElems
                              in
                                expandElems (r + 1, mulC (gR, gNew), acc @ shifted)
                              end
                          val nextElems = expandElems (1, gNew, List.map (fn (f, v) =>
                            (f, Vector.tabulate (kOld + 1, fn i =>
                              if i < kOld then Vector.sub (v, i) else zeroI))) curElems)
                        in
                          sylowStruct (newGens, nextElems, nextRels, pAfter)
                        end
                    end
              in
                sylowStruct ([], [(idForm, Vector.fromList [])], [], twoI)
              end
            val sylowResults = List.map sylowForPrime hFacs
            val maxRank = List.foldl (fn ((cs, _), acc) => Int.max (acc, List.length cs)) 0 sylowResults
            val cycAll = List.tabulate (maxRank, fn i =>
              List.foldl (fn ((cs, _), acc) =>
                let val off = maxRank - List.length cs in
                  if i >= off then IntInf.* (acc, List.nth (cs, i - off)) else acc
                end)
                oneI sylowResults)
            val gensAll = List.tabulate (maxRank, fn i =>
              List.foldl (fn ((_, gs), acc) =>
                let val off = maxRank - List.length gs in
                  if i >= off then mulC (acc, List.nth (gs, i - off)) else acc
                end)
                idForm sylowResults)
          in
            {
              disc = d,
              group = AbelianGroup.fromInvariants (0, cycAll),
              gens = gensAll,
              regulator = regBall,
              status = MathError.Unconditional
            }
          end
      end
  end

  (* ---- Hilbert class field: hilbert ---- *)

  fun complexPolyFromRoots (wp : int, roots : ComplexBall.t list) : ComplexBall.t vector =
    let
      fun mulLinear (cur : ComplexBall.t vector, r : ComplexBall.t) : ComplexBall.t vector =
        let val deg = Vector.length cur in
          Vector.tabulate (deg + 1, fn i =>
            let
              val cPrev = if i > 0 then Vector.sub (cur, i - 1) else ComplexBall.zero
              val cSelf = if i < deg then ComplexBall.mul wp (ComplexBall.neg r, Vector.sub (cur, i))
                          else ComplexBall.zero
            in
              ComplexBall.add wp (cPrev, cSelf)
            end)
        end
    in
      List.foldl (fn (r, acc) => mulLinear (acc, r)) (Vector.fromList [ComplexBall.one]) roots
    end

  fun roundComplexIntPoly (coeffs : ComplexBall.t vector) : IntPoly.t option =
    let
      val n = Vector.length coeffs
      fun loop (i, acc) =
        if i >= n then SOME (IntPoly.fromCoeffs (Vector.fromList (List.rev acc)))
        else
          let val ci = Vector.sub (coeffs, i) in
            if not (RealBall.containsZero (ComplexBall.im ci)) then NONE
            else
              case RealBall.roundInt (ComplexBall.re ci) of
                SOME v => loop (i + 1, v :: acc)
              | NONE => NONE
          end
    in
      loop (0, [])
    end

  fun evalRatPolyComplex (wp : int, p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val d = RatPoly.degree p
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let val ci = ComplexBall.fromRational wp (RatPoly.coeff (p, i)) in
            horner (i - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, z), ci))
          end
    in
      if d < 0 then ComplexBall.zero else horner (d, ComplexBall.zero)
    end

  fun roundComplexRatPoly (wp : int, coeffs : ComplexBall.t vector, maxDenom : IntInf.int,
                           roots : ComplexBall.t list) : RatPoly.t option =
    let
      val n = Vector.length coeffs
      fun loop (i, acc) =
        if i >= n then
          let val rp = RatPoly.fromCoeffs (Vector.fromList (List.rev acc)) in
            if List.all (fn z => ComplexBall.containsZero (evalRatPolyComplex (wp, rp, z))) roots then
              SOME rp
            else NONE
          end
        else
          let val ci = Vector.sub (coeffs, i) in
            if not (RealBall.containsZero (ComplexBall.im ci)) then NONE
            else
              let
                val r = BallAnalysis.bestAppr (ComplexBall.re ci, maxDenom)
              in
                loop (i + 1, r :: acc)
              end
              handle MathError.Error _ => NONE
          end
    in
      loop (0, [])
    end

  fun shrinkPolyCoeffs (p : IntPoly.t) : IntPoly.t =
    let
      val d = IntPoly.degree p
    in
      if d <= 1 then p
      else
        let
          fun valAt (c : IntInf.int, pr : IntInf.int) : int =
            if c = zeroI then 1000000
            else case MathBits.valuation (c, pr) of SOME (v, _) => v | NONE => 0
          (* Step 1: shrink leading coeff via x -> y / s where s^i | c_i for 1 <= i <= d *)
          val lc = IntPoly.lead p
          val lcFacs = #factors (FactorInt.factorInt (IntInf.abs lc))
          val sDown = List.foldl (fn ((pr, _), acc) =>
            let
              fun minK (i, best) =
                if i > d then best
                else minK (i + 1, Int.min (best, valAt (IntPoly.coeff (p, i), pr) div i))
              val k = minK (1, 1000000)
            in
              if k > 0 andalso k < 1000000 then IntInf.* (acc, powInf (pr, k)) else acc
            end) oneI lcFacs
          val p1 =
            if sDown = oneI then p
            else
              IntPoly.primitivePart (IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
                IntInf.quot (IntPoly.coeff (p, i), powInf (sDown, i)))))
          (* Step 2: shrink constant coeff via x -> s * z where s^(d-i) | c_i for 0 <= i < d *)
          val c0 = IntPoly.coeff (p1, 0)
        in
          if c0 = zeroI then p1
          else
            let
              val c0Facs = #factors (FactorInt.factorInt (IntInf.abs c0))
              val sUp = List.foldl (fn ((pr, _), acc) =>
                let
                  fun minK (i, best) =
                    if i >= d then best
                    else minK (i + 1, Int.min (best, valAt (IntPoly.coeff (p1, i), pr) div (d - i)))
                  val k = minK (0, 1000000)
                in
                  if k > 0 andalso k < 1000000 then IntInf.* (acc, powInf (pr, k)) else acc
                end) oneI c0Facs
            in
              if sUp = oneI then p1
              else
                IntPoly.primitivePart (IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
                  IntInf.quot (IntPoly.coeff (p1, i), powInf (sUp, d - i)))))
            end
        end
    end

  (* ---- Ray class group and Rank-1 Stark engine for real quadratic fields ---- *)

  type ray_group = {
    bnfK : Bnf.t,
    fIdl : Ideal.t,
    archMask : bool vector,
    bid : Ideal.bid,
    cyc : IntInf.int vector,
    order : IntInf.int,
    clGensCop : (IntInf.int * Ideal.t) list,
    clAlphas : Nf.elt vector,
    snfU : IntMat.t,
    keptRows : int vector,
    gensIdl : (IntInf.int vector * Nf.elt) vector,
    redCache : (Ideal.t * (IntInf.int list * Nf.elt)) list ref
  }

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int = FactorInt.gcd (a, b)

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (a, gcdInf (a, b)), b)

  fun idealFromFacs (k : Nf.t, facs : (Nf.prime_ideal * int) list) : Ideal.t =
    List.foldl (fn ((pr, e), acc) =>
      if e <= 0 then acc
      else Ideal.mul (k, acc, Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)))
      (Ideal.fromInt (k, oneI)) facs

  fun shrinkModM (k : Nf.t, mNorm : IntInf.int, x : Nf.elt) : Nf.elt =
    if mNorm <= zeroI then x
    else
      let
        val cs = Nf.toCoords x
        val n = Vector.length cs
      in
        if n <> 2 then x
        else
          let
            val r0 = Vector.sub (cs, 0)
            val r1 = Vector.sub (cs, 1)
          in
            if Rational.den r0 <> oneI orelse Rational.den r1 <> oneI then x
            else
              let
                val c0 = Rational.num r0
                val c1 = Rational.num r1
                val limit = IntInf.* (mNorm, IntInf.fromInt 1024)
              in
                if IntInf.abs c0 <= limit andalso IntInf.abs c1 <= limit then x
                else if #1 (Nf.sign k) <> 2 then x
                else
                  let
                    val signs = Nf.eltSign (k, x)
                    val s0 = Vector.sub (signs, 0)
                    val s1 = Vector.sub (signs, 1)
                  in
                    if s0 = 0 orelse s1 = 0 then x
                    else
                      let
                        val bits = Int.max (128, 64 + Int.max (MathBits.bitLength (IntInf.abs c0),
                                                               MathBits.bitLength (IntInf.abs c1)))
                        val kPrec = Nf.newPrec (k, bits)
                        val zk = Nf.zk kPrec
                        val w0 = Vector.sub (zk, 0)
                        val w1 = Vector.sub (zk, 1)
                        val rs = Nf.roots kPrec
                        val z0 = Vector.sub (rs, 0)
                        val z1 = Vector.sub (rs, 1)
                        fun evalReal (p : RatPoly.t, r : ComplexBall.t) : RealBall.t =
                          let
                            val deg = RatPoly.degree p
                            fun go (i, acc) =
                              if i < 0 then ComplexBall.re acc
                              else
                                let val ci = ComplexBall.fromRealBall (RealBall.fromRational bits (RatPoly.coeff (p, i))) in
                                  go (i - 1, ComplexBall.add bits (ComplexBall.mul bits (acc, r), ci))
                                end
                          in
                            go (deg, ComplexBall.zero)
                          end
                        val w00 = evalReal (w0, z0)
                        val w01 = evalReal (w1, z0)
                        val w10 = evalReal (w0, z1)
                        val w11 = evalReal (w1, z1)
                        val c0B = RealBall.fromIntInf c0
                        val c1B = RealBall.fromIntInf c1
                        val x0 = RealBall.add bits (RealBall.mul bits (c0B, w00), RealBall.mul bits (c1B, w01))
                        val x1 = RealBall.add bits (RealBall.mul bits (c0B, w10), RealBall.mul bits (c1B, w11))
                        val mB = RealBall.fromIntInf mNorm
                        val magB = RealBall.add bits (RealBall.fromInt 2,
                          RealBall.add bits (RealBall.add bits (RealBall.abs w00, RealBall.abs w01),
                                             RealBall.add bits (RealBall.abs w10, RealBall.abs w11)))
                        val targetAmp = RealBall.mul bits (RealBall.mul bits (RealBall.fromInt 2, mB), magB)
                        val t0 = if s0 > 0 then targetAmp else RealBall.neg targetAmp
                        val t1 = if s1 > 0 then targetAmp else RealBall.neg targetAmp
                        val rhs0 = RealBall.divide bits (RealBall.sub bits (x0, t0), mB)
                        val rhs1 = RealBall.divide bits (RealBall.sub bits (x1, t1), mB)
                        val det = RealBall.sub bits (RealBall.mul bits (w00, w11), RealBall.mul bits (w01, w10))
                      in
                        if RealBall.containsZero det then x
                        else
                          let
                            val q0R = RealBall.divide bits (RealBall.sub bits (
                              RealBall.mul bits (rhs0, w11), RealBall.mul bits (w01, rhs1)), det)
                            val q1R = RealBall.divide bits (RealBall.sub bits (
                              RealBall.mul bits (w00, rhs1), RealBall.mul bits (rhs0, w10)), det)
                            val q0 = BigFloat.roundInt (RealBall.mid q0R)
                            val q1 = BigFloat.roundInt (RealBall.mid q1R)
                            val y = Nf.fromCoords (Vector.fromList [
                              Rational.fromIntInf (IntInf.- (c0, IntInf.* (mNorm, q0))),
                              Rational.fromIntInf (IntInf.- (c1, IntInf.* (mNorm, q1)))
                            ])
                          in
                            if Nf.eltSign (k, y) = signs then y else x
                          end
                      end
                  end
              end
          end
      end

  fun rayClassGroup (bnfK : Bnf.t, fIdl : Ideal.t, archMask : bool vector) : ray_group =
    let
      val k = Bnf.nf bnfK
      val fNormVal = Rational.num (Ideal.norm (k, fIdl))
      val {group = clGrp, gens = clGens} = Bnf.classGroup bnfK
      val clCyc = AbelianGroup.invariants clGrp
      val fNormOne = Rational.num (Ideal.norm (k, fIdl)) = oneI andalso
                     Rational.den (Ideal.norm (k, fIdl)) = oneI
      val clGensCop = ListPair.map (fn (di, gi) =>
        if fNormOne then (di, gi)
        else
          let
            val cop = Ideal.coprime (k, gi, fIdl)
            val gCop = Ideal.mul (k, Ideal.hnf (k, [cop]), gi)
          in
            (di, gCop)
          end) (clCyc, clGens)
      val bid = Ideal.star (k, (fIdl, archMask))
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val bidGens = Ideal.bidGens bid
      val sLen = List.length clGensCop
      val tLen = List.length bidCyc
      val dim = sLen + tLen
    in
      if dim = 0 then
        {
          bnfK = bnfK, fIdl = fIdl, archMask = archMask, bid = bid,
          cyc = Vector.fromList [], order = oneI, clGensCop = [],
          clAlphas = Vector.fromList [],
          snfU = IntMat.identity 0, keptRows = Vector.fromList [],
          gensIdl = Vector.fromList [],
          redCache = ref []
        }
      else
        let
          val allUnits = #2 (Bnf.torsionUnit bnfK) :: Bnf.fundUnits bnfK
          val uLogs = List.map (fn u => Ideal.log (k, u, bid)) allUnits
          val clRelPairs = List.map (fn (di, gCop) =>
            let val alpha = Option.valOf (#generator (Bnf.isPrincipal (bnfK, Ideal.pow (k, gCop, di)))) in
              (alpha, Ideal.log (k, alpha, bid))
            end) clGensCop
          val clAlphas = Vector.fromList (List.map #1 clRelPairs)
          val clRelLogs = List.map #2 clRelPairs
          val nU = List.length uLogs
          val nCols = dim + nU
          val mat = IntMat.tabulate (dim, nCols, fn (r, c) =>
            if c < sLen then
              if r = c then #1 (List.nth (clGensCop, c))
              else if r >= sLen then IntInf.~ (List.nth (List.nth (clRelLogs, c), r - sLen))
              else zeroI
            else if c < dim then
              if r = c then List.nth (bidCyc, c - sLen) else zeroI
            else
              let val uIdx = c - dim in
                if r >= sLen then List.nth (List.nth (uLogs, uIdx), r - sLen) else zeroI
              end)
          val hFull = IntMat.colHnf mat
          val hCols = IntMat.cols hFull
          val hSq = IntMat.tabulate (dim, dim, fn (r, c) => IntMat.sub (hFull, r, hCols - dim + c))
          val {u = snfU, d = snfDiag, ...} = IntMat.snfWithTransforms hSq
          val uInv =
            case RatMat.invOpt (RatMat.fromIntMat snfU) of
              SOME rInv => #1 (RatMat.clearDenom rInv)
            | NONE => IntMat.identity dim
          val keptList =
            let
              fun collect (i, acc) =
                if i >= dim then List.rev acc
                else if IntInf.> (Vector.sub (snfDiag, i), oneI) then collect (i + 1, i :: acc)
                else collect (i + 1, acc)
            in
              collect (0, [])
            end
          val keptRows = Vector.fromList keptList
          val cyc = Vector.map (fn idx => Vector.sub (snfDiag, idx)) keptRows
          val order = Vector.foldl IntInf.* oneI cyc
          val clCopVec = Vector.fromList clGensCop
          val bidGenVec = Vector.fromList bidGens
          val bidCycVec = Vector.fromList bidCyc
          val clRelVec = Vector.fromList (List.map Vector.fromList clRelLogs)
          val gensIdl = Vector.map (fn rowIdx =>
            let
              val rqVec = Vector.tabulate (sLen, fn i =>
                let
                  val (di, _) = Vector.sub (clCopVec, i)
                  val u = IntMat.sub (uInv, i, rowIdx)
                  val rem = IntInf.mod (u, di)
                in
                  (rem, IntInf.quot (IntInf.- (u, rem), di))
                end)
              val expCl = Vector.map #1 rqVec
              fun mulBid (j, acc) =
                if j >= tLen then acc
                else
                  let
                    val bj = Vector.sub (bidCycVec, j)
                    val gj = Vector.sub (bidGenVec, j)
                    fun addExtra (i, s) =
                      if i >= sLen then s
                      else
                        let val q = #2 (Vector.sub (rqVec, i)) in
                          addExtra (i + 1, IntInf.+ (s, IntInf.* (q, Vector.sub (Vector.sub (clRelVec, i), j))))
                        end
                    val rawE = IntInf.+ (IntMat.sub (uInv, sLen + j, rowIdx), addExtra (0, zeroI))
                    val e = IntInf.mod (rawE, bj)
                  in
                    if e = zeroI then mulBid (j + 1, acc)
                    else
                      let
                        fun powModM (base : Nf.elt, exp : IntInf.int) : Nf.elt =
                          let
                            fun loop (b, p, rAcc) =
                              if p <= zeroI then rAcc
                              else
                                let
                                  val rNext = if IntInf.rem (p, twoI) = oneI then
                                    shrinkModM (k, fNormVal, Nf.eltMul (k, rAcc, b))
                                  else rAcc
                                  val pHalf = IntInf.quot (p, twoI)
                                in
                                  if pHalf <= zeroI then rNext
                                  else loop (shrinkModM (k, fNormVal, Nf.eltMul (k, b, b)), pHalf, rNext)
                                end
                          in
                            loop (shrinkModM (k, fNormVal, base), exp, Nf.one k)
                          end
                      in
                        mulBid (j + 1, shrinkModM (k, fNormVal, Nf.eltMul (k, acc, powModM (gj, e))))
                      end
                  end
            in
              (expCl, mulBid (0, Nf.one k))
            end) keptRows
        in
          {
            bnfK = bnfK, fIdl = fIdl, archMask = archMask, bid = bid,
            cyc = cyc, order = order, clGensCop = clGensCop,
            clAlphas = clAlphas,
            snfU = snfU, keptRows = keptRows, gensIdl = gensIdl,
            redCache = ref []
          }
        end
    end

  fun mapPairToRayGroup (rg : ray_group, idl : Ideal.t, elt : Nf.elt) : IntInf.int vector =
    let
      val cyc = #cyc rg
      val kRank = Vector.length cyc
    in
      if kRank = 0 then Vector.fromList []
      else
        let
          val bnfK = #bnfK rg
          val k = Bnf.nf bnfK
          val clGensCop = #clGensCop rg
          val sLen = List.length clGensCop
          val (cPrimes, beta) =
            if sLen = 0 then
              ([], Option.valOf (#generator (Bnf.isPrincipal (bnfK, idl))))
            else
              let
                val {classCoords = cs, generator = genOpt} = Bnf.isPrincipal (bnfK, idl)
                val cp = ListPair.map (fn ((di, _), ci) =>
                  IntInf.mod (IntInf.- (di, ci), di)) (clGensCop, cs)
                val betaElt =
                  if List.all (fn c => c = zeroI) cp then Option.valOf genOpt
                  else
                    let
                      val comb = ListPair.foldl (fn ((_, gCop), c, acc) =>
                        if c = zeroI then acc
                        else Ideal.mul (k, acc, Ideal.pow (k, gCop, c))) idl (clGensCop, cp)
                    in
                      Option.valOf (#generator (Bnf.isPrincipal (bnfK, comb)))
                    end
              in
                (cp, betaElt)
              end
          val fullElt = Nf.eltMul (k, elt, beta)
          val bLog = Ideal.log (k, fullElt, #bid rg)
          val rawVec = Vector.fromList (List.map IntInf.~ cPrimes @ bLog)
          val dim = Vector.length rawVec
          val snfU = #snfU rg
          val keptRows = #keptRows rg
        in
          Vector.tabulate (kRank, fn rIdx =>
            let
              val row = Vector.sub (keptRows, rIdx)
              val modM = Vector.sub (cyc, rIdx)
              fun dot (j, acc) =
                if j >= dim then acc
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (snfU, row, j),
                                                          Vector.sub (rawVec, j))))
            in
              IntInf.mod (dot (0, zeroI), modM)
            end)
        end
    end

  fun mapPrincipalEltToRayGroup (rg : ray_group, alpha : Nf.elt) : IntInf.int vector =
    let
      val cyc = #cyc rg
      val kRank = Vector.length cyc
    in
      if kRank = 0 then Vector.fromList []
      else
        let
          val bnfK = #bnfK rg
          val k = Bnf.nf bnfK
          val sLen = List.length (#clGensCop rg)
          val bLog = Ideal.log (k, alpha, #bid rg)
          val rawVec = Vector.fromList (List.tabulate (sLen, fn _ => zeroI) @ bLog)
          val dim = Vector.length rawVec
          val snfU = #snfU rg
          val keptRows = #keptRows rg
        in
          Vector.tabulate (kRank, fn rIdx =>
            let
              val row = Vector.sub (keptRows, rIdx)
              val modM = Vector.sub (cyc, rIdx)
              fun dot (j, acc) =
                if j >= dim then acc
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (snfU, row, j),
                                                          Vector.sub (rawVec, j))))
            in
              IntInf.mod (dot (0, zeroI), modM)
            end)
        end
    end

  fun mapIdealToRayGroup (rg : ray_group, idl : Ideal.t) : IntInf.int vector =
    let
      val cyc = #cyc rg
      val kRank = Vector.length cyc
    in
      if kRank = 0 then Vector.fromList []
      else
        let
          val bnfK = #bnfK rg
          val k = Bnf.nf bnfK
          val clGensCop = #clGensCop rg
          val sLen = List.length clGensCop
          val (redIdl, factor) = Ideal.red (k, idl, NONE)
          val rc = #redCache rg
          val (cPrimes, beta) =
            case List.find (fn (r0, _) => r0 = redIdl) (!rc) of
              SOME (_, res) => res
            | NONE =>
                let
                  val res =
                    if sLen = 0 then
                      ([], Option.valOf (#generator (Bnf.isPrincipal (bnfK, redIdl))))
                    else
                      let
                        val {classCoords = cs, generator = genOpt} = Bnf.isPrincipal (bnfK, redIdl)
                        val cp = ListPair.map (fn ((di, _), ci) =>
                          IntInf.mod (IntInf.- (di, ci), di)) (clGensCop, cs)
                        val betaElt =
                          if List.all (fn c => c = zeroI) cp then Option.valOf genOpt
                          else
                            let
                              val comb = ListPair.foldl (fn ((_, gCop), c, acc) =>
                                if c = zeroI then acc
                                else Ideal.mul (k, acc, Ideal.pow (k, gCop, c))) redIdl (clGensCop, cp)
                            in
                              Option.valOf (#generator (Bnf.isPrincipal (bnfK, comb)))
                            end
                      in
                        (cp, betaElt)
                      end
                in
                  rc := (redIdl, res) :: (!rc);
                  res
                end
          val fullElt = Nf.eltDiv (k, beta, factor)
          val bLog = Ideal.log (k, fullElt, #bid rg)
          val rawVec = Vector.fromList (List.map IntInf.~ cPrimes @ bLog)
          val dim = Vector.length rawVec
          val snfU = #snfU rg
          val keptRows = #keptRows rg
        in
          Vector.tabulate (kRank, fn rIdx =>
            let
              val row = Vector.sub (keptRows, rIdx)
              val modM = Vector.sub (cyc, rIdx)
              fun dot (j, acc) =
                if j >= dim then acc
                else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (snfU, row, j),
                                                          Vector.sub (rawVec, j))))
            in
              IntInf.mod (dot (0, zeroI), modM)
            end)
        end
    end

  fun enumerateRayGroup (rg : ray_group) : (IntInf.int vector * Ideal.t * Nf.elt) vector =
    let
      val k = Bnf.nf (#bnfK rg)
      val cyc = #cyc rg
      val gens = #gensIdl rg
      val clVec = Vector.fromList (#clGensCop rg)
      val clAlphas = #clAlphas rg
      val sLen = Vector.length clVec
      val r = Vector.length cyc
      val idOne = Ideal.fromInt (k, oneI)
      val eltOne = Nf.one k
      val zeroCl = Vector.tabulate (sLen, fn _ => zeroI)
      val fNormVal = Rational.num (Ideal.norm (k, #fIdl rg))
      fun mulExpPair (e1 : IntInf.int vector, x1 : Nf.elt, e2 : IntInf.int vector, x2 : Nf.elt)
            : IntInf.int vector * Nf.elt =
        let
          val xRef = ref (shrinkModM (k, fNormVal, Nf.eltMul (k, x1, x2)))
          val eNew = Vector.tabulate (sLen, fn i =>
            let
              val (di, _) = Vector.sub (clVec, i)
              val sumE = IntInf.+ (Vector.sub (e1, i), Vector.sub (e2, i))
              val (q, rem) = IntInf.quotRem (sumE, di)
            in
              if q > zeroI then
                xRef := shrinkModM (k, fNormVal,
                  Nf.eltMul (k, !xRef, Nf.eltPow (k, Vector.sub (clAlphas, i), q)))
              else ();
              rem
            end)
        in
          (eNew, !xRef)
        end
      fun evalExpIdl (eVec : IntInf.int vector) : Ideal.t =
        let
          fun go (i, acc) =
            if i >= sLen then acc
            else
              let val ei = Vector.sub (eVec, i) in
                if ei = zeroI then go (i + 1, acc)
                else
                  let val (_, gCop) = Vector.sub (clVec, i) in
                    go (i + 1, Ideal.mul (k, acc, Ideal.pow (k, gCop, ei)))
                  end
              end
        in
          go (0, idOne)
        end
      fun build (i : int, cur : (IntInf.int list * IntInf.int vector * Nf.elt) list) =
        if i >= r then
          Vector.fromList (List.map (fn (cs, eCl, elt) =>
            (Vector.fromList (List.rev cs), evalExpIdl eCl, elt)) cur)
        else
          let
            val ci = IntInf.toInt (Vector.sub (cyc, i))
            val (giCl, giElt) = Vector.sub (gens, i)
            fun addPowers (v, powCl, powElt, acc) =
              if v >= ci then acc
              else
                let
                  val step = List.map (fn (cs, eCl, elt) =>
                    if v = 0 then (zeroI :: cs, eCl, elt)
                    else
                      let val (eNew, eltNew) = mulExpPair (eCl, elt, powCl, powElt) in
                        (IntInf.fromInt v :: cs, eNew, eltNew)
                      end) cur
                  val (nextCl, nextElt) =
                    if v + 1 >= ci then (powCl, powElt)
                    else mulExpPair (powCl, powElt, giCl, giElt)
                in
                  addPowers (v + 1, nextCl, nextElt, step @ acc)
                end
          in
            build (i + 1, addPowers (0, zeroCl, eltOne, []))
          end
    in
      build (0, [([], zeroCl, eltOne)])
    end

  fun addCoordsMod (cyc : IntInf.int vector, a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length cyc, fn i =>
      IntInf.mod (IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)), Vector.sub (cyc, i)))

  fun heckeLDerivAt0 (prec : int, d : IntInf.int, k : Nf.t, fPrim : Ideal.t,
                      rgPrim : ray_group, chiPrim : IntInf.int vector,
                      bplus : ray_group, chiBplus : IntInf.int vector, nFq : IntInf.int,
                      primeBplusCacheRef : (int * IntInf.int vector) list option array ref) : ComplexBall.t =
    let
      val cyc = #cyc rgPrim
      val r = Vector.length cyc
      val ordLcm = Vector.foldl lcmInf oneI cyc
      val mInt = IntInf.toInt ordLcm
      val twoPi = RealConst.tau prec
      val rootsOfU = Vector.tabulate (mInt, fn j =>
        if j = 0 then ComplexBall.one
        else
          let
            val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec
              (Rational.make (IntInf.fromInt j, ordLcm)))
          in
            ComplexElem.exp prec (ComplexBall.rect (RealBall.zero, ang))
          end)
      val weights = Vector.tabulate (r, fn i => IntInf.quot (ordLcm, Vector.sub (cyc, i)))
      val cycBp = #cyc bplus
      val rBp = Vector.length cycBp
      val lcmBp = Vector.foldl lcmInf oneI cycBp
      val bpInt = IntInf.toInt lcmBp
      val rootsUBp = Vector.tabulate (bpInt, fn j =>
        if j = 0 then ComplexBall.one
        else
          let
            val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec
              (Rational.make (IntInf.fromInt j, lcmBp)))
          in
            ComplexElem.exp prec (ComplexBall.rect (RealBall.zero, ang))
          end)
      val weightsBp = Vector.tabulate (rBp, fn i => IntInf.quot (lcmBp, Vector.sub (cycBp, i)))
      fun evalChiBpCoords (coords : IntInf.int vector) : ComplexBall.t =
        let
          fun sumE (i, acc) =
            if i >= rBp then IntInf.toInt (IntInf.mod (acc, lcmBp))
            else sumE (i + 1, IntInf.+ (acc, IntInf.* (IntInf.* (Vector.sub (chiBplus, i),
              Vector.sub (coords, i)), Vector.sub (weightsBp, i))))
        in
          Vector.sub (rootsUBp, sumE (0, zeroI))
        end
      val fPrimFacs = Ideal.factor (k, fPrim)
      val nFPrim = Rational.num (Ideal.norm (k, fPrim))
      fun evalChiCoords (coords : IntInf.int vector) : ComplexBall.t =
        let
          fun sumExp (i, acc) =
            if i >= r then IntInf.toInt (IntInf.mod (acc, ordLcm))
            else
              let val term = IntInf.* (IntInf.* (Vector.sub (chiPrim, i), Vector.sub (coords, i)),
                                       Vector.sub (weights, i)) in
                sumExp (i + 1, IntInf.+ (acc, term))
              end
        in
          Vector.sub (rootsOfU, sumExp (0, zeroI))
        end
      fun evalChi (idl : Ideal.t) : ComplexBall.t =
        evalChiCoords (mapIdealToRayGroup (rgPrim, idl))
      fun isDividingF pr = List.exists (fn (pr2, _) => pr2 = pr) fPrimFacs
      val cacheLimitRef = ref 0
      val cacheArrRef : ComplexBall.t array ref = ref (Array.array (1, ComplexBall.zero))
      fun ensureAn (wp : int, nMax : int) : ComplexBall.t vector =
        let
          val () =
            if nMax + 1 > Array.length (!primeBplusCacheRef) then
              let
                val oldArr = !primeBplusCacheRef
                val oldLen = Array.length oldArr
                val newArr = Array.array (nMax + 1, NONE)
                fun copy i =
                  if i >= oldLen then ()
                  else (Array.update (newArr, i, Array.sub (oldArr, i)); copy (i + 1))
              in
                copy 0;
                primeBplusCacheRef := newArr
              end
            else ()
          val bpCache = !primeBplusCacheRef
          val arr =
            if nMax <= !cacheLimitRef then !cacheArrRef
            else
              let
                val a = Array.array (nMax + 1, ComplexBall.zero)
                val () = Array.update (a, 1, ComplexBall.one)
                val primes = Prime.primesInRange (twoI, IntInf.fromInt nMax)
                val nMaxInf = IntInf.fromInt nMax
                fun processPrime (p : IntInf.int) : unit =
                  let
                    val pInt = IntInf.toInt p
                    val pSq = IntInf.* (p, p)
                    val isInertOdd =
                      IntInf.> (p, twoI) andalso IntInf.rem (d, p) <> zeroI andalso
                      ArithFn.kronecker (d, p) < 0
                    fun applyPrimePows (pPows : (int * ComplexBall.t) list) : unit =
                      if List.null pPows then ()
                      else
                        let
                          val maxM = nMax div pInt
                          fun loopM m =
                            if m < 1 then ()
                            else
                              (if m mod pInt <> 0 andalso not (ComplexBall.isZero (Array.sub (a, m))) then
                                 let val am = Array.sub (a, m) in
                                   List.app (fn (peInt, ape) =>
                                     let val target = m * peInt in
                                       if target <= nMax then
                                         Array.update (a, target, ComplexBall.mul wp (am, ape))
                                       else ()
                                     end) pPows
                                 end
                               else ();
                               loopM (m - 1))
                        in
                          loopM maxM;
                          List.app (fn (peInt, ape) =>
                            if peInt <= nMax then Array.update (a, peInt, ape) else ()) pPows
                        end
                    val coprimeToFq = IntInf.rem (nFq, p) <> zeroI
                  in
                    if isInertOdd then
                      if IntInf.> (pSq, nMaxInf) then ()
                      else if IntInf.rem (nFPrim, p) = zeroI then ()
                      else
                        let
                          val cp =
                            if coprimeToFq then
                              (case Array.sub (bpCache, pInt) of
                                 SOME [(_, coords)] => evalChiBpCoords coords
                               | _ =>
                                   let
                                     val pElt = Nf.fromCoords (Vector.tabulate (Nf.degree k, fn idx =>
                                       if idx = 0 then Rational.fromIntInf p else Rational.zero))
                                     val coords = mapPrincipalEltToRayGroup (bplus, pElt)
                                   in
                                     Array.update (bpCache, pInt, SOME [(2, coords)]);
                                     evalChiBpCoords coords
                                   end)
                            else
                              let
                                val pElt = Nf.fromCoords (Vector.tabulate (Nf.degree k, fn idx =>
                                  if idx = 0 then Rational.fromIntInf p else Rational.zero))
                              in
                                evalChiCoords (mapPrincipalEltToRayGroup (rgPrim, pElt))
                              end
                          fun buildEven (e, pe, curVal, acc) =
                            if IntInf.> (pe, nMaxInf) then acc
                            else
                              let val nextV = ComplexBall.mul wp (curVal, cp) in
                                buildEven (e + 2, IntInf.* (pe, pSq), nextV,
                                  (IntInf.toInt pe, nextV) :: acc)
                              end
                        in
                          applyPrimePows (buildEven (2, pSq, ComplexBall.one, []))
                        end
                    else
                      let
                        val cPrs =
                          if coprimeToFq then
                            (case Array.sub (bpCache, pInt) of
                               SOME lst => List.map (fn (fDeg, coords) => (fDeg, evalChiBpCoords coords)) lst
                             | NONE =>
                                 let
                                   val prs = Ideal.primeDec (k, p, NONE)
                                   val entries =
                                     case prs of
                                       [pr1, pr2] =>
                                         if #f pr1 = 1 andalso #f pr2 = 1 then
                                           let
                                             val c1 = mapIdealToRayGroup (bplus, Ideal.fromPrime (k, pr1))
                                             val pElt = Nf.fromCoords (Vector.tabulate (Nf.degree k, fn idx =>
                                               if idx = 0 then Rational.fromIntInf p else Rational.zero))
                                             val cP = mapPrincipalEltToRayGroup (bplus, pElt)
                                             val c2 = Vector.tabulate (rBp, fn idx =>
                                               IntInf.mod (IntInf.- (Vector.sub (cP, idx), Vector.sub (c1, idx)),
                                                           Vector.sub (cycBp, idx)))
                                           in
                                             [(1, c1), (1, c2)]
                                           end
                                         else
                                           List.map (fn pr =>
                                             (#f pr, mapIdealToRayGroup (bplus, Ideal.fromPrime (k, pr)))) prs
                                     | _ =>
                                         List.map (fn pr =>
                                           (#f pr, mapIdealToRayGroup (bplus, Ideal.fromPrime (k, pr)))) prs
                                 in
                                   Array.update (bpCache, pInt, SOME entries);
                                   List.map (fn (fDeg, coords) => (fDeg, evalChiBpCoords coords)) entries
                                 end)
                          else
                            let val prs = Ideal.primeDec (k, p, NONE) in
                              List.map (fn pr =>
                                if isDividingF pr then (#f pr, ComplexBall.zero)
                                else (#f pr, evalChi (Ideal.fromPrime (k, pr)))) prs
                            end
                      in
                        case cPrs of
                          [(1, c1)] =>
                            if ComplexBall.isZero c1 then ()
                            else
                              let
                                fun build (pe, curVal, acc) =
                                  if IntInf.> (pe, nMaxInf) then acc
                                  else
                                    let val nextV = ComplexBall.mul wp (curVal, c1) in
                                      build (IntInf.* (pe, p), nextV, (IntInf.toInt pe, nextV) :: acc)
                                    end
                              in
                                applyPrimePows (build (p, ComplexBall.one, []))
                              end
                        | [(2, c1)] =>
                            if IntInf.> (pSq, nMaxInf) orelse ComplexBall.isZero c1 then ()
                            else
                              let
                                fun buildEven (pe, curVal, acc) =
                                  if IntInf.> (pe, nMaxInf) then acc
                                  else
                                    let val nextV = ComplexBall.mul wp (curVal, c1) in
                                      buildEven (IntInf.* (pe, pSq), nextV,
                                        (IntInf.toInt pe, nextV) :: acc)
                                    end
                              in
                                applyPrimePows (buildEven (pSq, ComplexBall.one, []))
                              end
                        | [(1, c1), (1, c2)] =>
                            let
                              val maxE = #1 (MathBits.logInt (nMaxInf, p))
                              val p1Arr = Array.array (maxE + 1, ComplexBall.one)
                              val p2Arr = Array.array (maxE + 1, ComplexBall.one)
                              fun fillP e =
                                if e > maxE then ()
                                else (Array.update (p1Arr, e, ComplexBall.mul wp (Array.sub (p1Arr, e - 1), c1));
                                      Array.update (p2Arr, e, ComplexBall.mul wp (Array.sub (p2Arr, e - 1), c2));
                                      fillP (e + 1))
                              val () = fillP 1
                              fun buildMix (e, pe, acc) =
                                if e > maxE then acc
                                else
                                  let
                                    fun sumJ (j, s) =
                                      if j > e then s
                                      else sumJ (j + 1, ComplexBall.add wp (s,
                                        ComplexBall.mul wp (Array.sub (p1Arr, j), Array.sub (p2Arr, e - j))))
                                    val ape = sumJ (0, ComplexBall.zero)
                                    val nextAcc =
                                      if ComplexBall.isZero ape then acc
                                      else (IntInf.toInt pe, ape) :: acc
                                  in
                                    buildMix (e + 1, IntInf.* (pe, p), nextAcc)
                                  end
                            in
                              applyPrimePows (buildMix (1, p, []))
                            end
                        | _ => ()
                      end
                  end
              in
                Vector.app processPrime primes;
                cacheLimitRef := nMax;
                cacheArrRef := a;
                a
              end
        in
          Vector.tabulate (nMax, fn i => Array.sub (arr, i + 1))
        end
      val spec : LSeries.spec = {
        an = fn wp => fn nMax => ensureAn (wp, nMax),
        dualAn = NONE,
        gammaShifts = [ComplexBall.zero, ComplexBall.one],
        weight = 1,
        conductor = RealBall.fromIntInf (IntInf.* (d, nFPrim)),
        rootNumber = NONE,
        poles = []
      }
      val box : LSeries.domain_box = {
        center = RealBall.zero,
        halfWidth = RealBall.fromRational prec (Rational.make (oneI, fourI)),
        tMax = RealBall.zero,
        derivOrder = 1
      }
      val hL = LSeries.init prec (spec, box)
      val {value, ...} = LSeries.eval prec (hL, ComplexBall.zero, 1)
    in
      value
    end

  fun lllLindep2 (prec : int, cj : RealBall.t, w0 : RealBall.t) : (IntInf.int * IntInf.int * IntInf.int) option =
    let
      val shiftBits = Int.max (80, prec - 32)
      val cScale = IntInf.<< (oneI, Word.fromInt shiftBits)
      val cBall = RealBall.fromIntInf cScale
      val qC = BigFloat.roundInt (RealBall.mid (RealBall.mul prec (cBall, cj)))
      val qW = BigFloat.roundInt (RealBall.mid (RealBall.mul prec (cBall, w0)))
      val lat = IntMat.fromRows (Vector.fromList [
        Vector.fromList [oneI, zeroI, zeroI],
        Vector.fromList [zeroI, oneI, zeroI],
        Vector.fromList [qC, cScale, qW]
      ])
      val uRed = lllCols {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100),
                          removeDeps = false} lat
      val r0 = IntMat.sub (uRed, 0, 0)
      val r1 = IntMat.sub (uRed, 1, 0)
      val r2 = IntMat.sub (uRed, 2, 0)
    in
      if r0 = zeroI then NONE
      else
        let
          val (s0, s1, s2) =
            if IntInf.< (r0, zeroI) then (IntInf.~ r0, IntInf.~ r1, IntInf.~ r2)
            else (r0, r1, r2)
          val maxBits = Int.max (24, (shiftBits div 3) - 4)
        in
          if MathBits.bitLength s0 > maxBits orelse
             MathBits.bitLength (IntInf.abs s1) > maxBits + 8 orelse
             MathBits.bitLength (IntInf.abs s2) > maxBits + 8 then NONE
          else
            let
              val lhs = RealBall.mul prec (RealBall.fromIntInf s0, cj)
              val rhs = RealBall.add prec (RealBall.fromIntInf (IntInf.~ s1),
                RealBall.mul prec (RealBall.fromIntInf (IntInf.~ s2), w0))
              val diff = RealBall.abs (RealBall.sub prec (lhs, rhs))
              val tolShift = Word.fromInt (Int.max (48, shiftBits - 24))
              val tol = RealBall.fromRational prec (Rational.make (oneI, IntInf.<< (oneI, tolShift)))
            in
              if RealBall.provablyLt (diff, tol) then SOME (s0, IntInf.~ s1, IntInf.~ s2)
              else NONE
            end
        end
    end

  fun realPolyNormOverK (d : IntInf.int, aPoly : RatPoly.t, bPoly : RatPoly.t) : IntPoly.t =
    let
      val kPol = poly d
      val t = IntInf.~ (IntPoly.coeff (kPol, 1))
      val n = IntPoly.coeff (kPol, 0)
      val a2 = RatPoly.mul (aPoly, aPoly)
      val ab = RatPoly.scale (Rational.fromIntInf t, RatPoly.mul (aPoly, bPoly))
      val b2 = RatPoly.scale (Rational.fromIntInf n, RatPoly.mul (bPoly, bPoly))
      val nPoly = RatPoly.add (RatPoly.add (a2, ab), b2)
    in
      #1 (RatPoly.clearDenom nPoly)
    end

  fun realRootsRealPoly (wp : int, coeffs : RealBall.t vector) : RealBall.t list =
    let
      val deg = Vector.length coeffs - 1
    in
      if deg <= 0 then []
      else
        let
          val cPoly = Vector.map ComplexBall.fromRealBall coeffs
          fun evalP (z : ComplexBall.t) : ComplexBall.t =
            let
              fun go (i, acc) =
                if i < 0 then acc
                else go (i - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, z), Vector.sub (cPoly, i)))
            in
              go (deg, ComplexBall.zero)
            end
          fun evalDP (z : ComplexBall.t) : ComplexBall.t =
            let
              fun go (i, acc) =
                if i < 1 then acc
                else
                  let val ci = ComplexBall.scale wp (RealBall.fromInt i, Vector.sub (cPoly, i)) in
                    go (i - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, z), ci))
                  end
            in
              go (deg, ComplexBall.zero)
            end
          val twoPi = RealConst.tau wp
          val rArr = Array.tabulate (deg, fn i =>
            let
              val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp
                (Rational.make (IntInf.fromInt (2 * i + 1), IntInf.fromInt (2 * deg))))
              val off = ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
            in
              ComplexBall.add wp (ComplexBall.fromInt 2, ComplexBall.scale wp (RealBall.fromInt 2, off))
            end)
          fun iter step =
            if step >= 32 then ()
            else
              let
                fun upd i =
                  if i >= deg then ()
                  else
                    let
                      val zi =
                        if step < 6 then Array.sub (rArr, i)
                        else ComplexBall.rect (RealBall.fromBigFloat (RealBall.mid (ComplexBall.re (Array.sub (rArr, i)))),
                                               RealBall.fromBigFloat (RealBall.mid (ComplexBall.im (Array.sub (rArr, i)))))
                      val pv = evalP zi
                      val dpv = evalDP zi
                    in
                      if ComplexBall.isZero pv orelse ComplexBall.isZero dpv then upd (i + 1)
                      else
                        let
                          val ratio = ComplexBall.divide wp (pv, dpv)
                          fun sumInv (j, acc) =
                            if j >= deg then acc
                            else if j = i then sumInv (j + 1, acc)
                            else
                              let val diff = ComplexBall.sub wp (zi, Array.sub (rArr, j)) in
                                if ComplexBall.isZero diff then sumInv (j + 1, acc)
                                else sumInv (j + 1, ComplexBall.add wp (acc, ComplexBall.inv wp diff))
                              end
                          val s = sumInv (0, ComplexBall.zero)
                          val den = ComplexBall.sub wp (ComplexBall.one, ComplexBall.mul wp (ratio, s))
                          val delta = if ComplexBall.isZero den then ratio else ComplexBall.divide wp (ratio, den)
                        in
                          Array.update (rArr, i, ComplexBall.sub wp (zi, delta));
                          upd (i + 1)
                        end
                    end
              in
                upd 0;
                iter (step + 1)
              end
          val () = iter 0
        in
          List.tabulate (deg, fn i => ComplexBall.re (Array.sub (rArr, i)))
        end
    end

  fun fastReducePoly (p : IntPoly.t) : IntPoly.t =
    let
      val p0 = shrinkPolyCoeffs p
      val d = IntPoly.degree p0
      fun bestOf (ps : IntPoly.t list, cur : IntPoly.t) : IntPoly.t =
        List.foldl (fn (q, best) =>
          if IntPoly.degree q = d andalso
             IntInf.< (IntInf.abs (IntPoly.disc q), IntInf.abs (IntPoly.disc best)) then q
          else best) cur ps
      fun tryOrd q =
        if d <= 8 andalso PolyFactor.isIrreducibleInt q then
          (bestOf (Nf.polRedOrd q, q) handle MathError.Error _ => q)
        else q
      val p1 = tryOrd p0
      val p2 = if d <= 6 then tryOrd p1 else p1
      val discBits = MathBits.bitLength (IntInf.abs (IntPoly.disc p2))
    in
      if discBits <= 120 andalso d <= 8 then
        (#1 (Nf.polRedBest p2) handle MathError.Error _ => p2)
      else p2
    end

  fun polyRelCompositum (d : IntInf.int, a1 : RatPoly.t, b1 : RatPoly.t,
                         a2 : RatPoly.t, b2 : RatPoly.t) : RatPoly.t * RatPoly.t * IntPoly.t =
    let
      val kPol = poly d
      val tr = Rational.fromIntInf (IntInf.~ (IntPoly.coeff (kPol, 1)))
      val nm = Rational.fromIntInf (IntPoly.coeff (kPol, 0))
      (* Element u + v*w of K where w^2 = tr*w - nm *)
      val kZero = (Rational.zero, Rational.zero)
      val kOne = (Rational.one, Rational.zero)
      fun kIsZero ((u, v) : Rational.t * Rational.t) =
        Rational.isZero u andalso Rational.isZero v
      fun kAdd ((u1, v1), (u2, v2)) = (Rational.+ (u1, u2), Rational.+ (v1, v2))
      fun kSub ((u1, v1), (u2, v2)) = (Rational.- (u1, u2), Rational.- (v1, v2))
      fun kNeg (u, v) = (Rational.~ u, Rational.~ v)
      fun kMul ((u1, v1), (u2, v2)) =
        let
          val u = Rational.- (Rational.* (u1, u2), Rational.* (nm, Rational.* (v1, v2)))
          val v = Rational.+ (Rational.+ (Rational.* (u1, v2), Rational.* (v1, u2)),
                              Rational.* (tr, Rational.* (v1, v2)))
        in
          (u, v)
        end
      fun kInv (u, v) =
        let
          val n = Rational.+ (Rational.+ (Rational.* (u, u), Rational.* (tr, Rational.* (u, v))),
                              Rational.* (nm, Rational.* (v, v)))
          val up = Rational.+ (u, Rational.* (tr, v))
          val vp = Rational.~ v
        in
          (Rational./ (up, n), Rational./ (vp, n))
        end
      fun coeffK (aP, bP, i) = (RatPoly.coeff (aP, i), RatPoly.coeff (bP, i))
      val m1 = Int.max (RatPoly.degree a1, RatPoly.degree b1)
      val m2 = Int.max (RatPoly.degree a2, RatPoly.degree b2)
      val m = m1 * m2
      val dim = m1 + m2
      fun sylDet (mat : (Rational.t * Rational.t) array array) : Rational.t * Rational.t =
        let
          fun elim (col, detAcc) =
            if col >= dim then detAcc
            else
              let
                fun findPiv r =
                  if r >= dim then ~1
                  else if not (kIsZero (Array.sub (Array.sub (mat, r), col))) then r
                  else findPiv (r + 1)
                val piv = findPiv col
              in
                if piv < 0 then kZero
                else
                  let
                    val nextDet =
                      if piv <> col then
                        let
                          val tmp = Array.sub (mat, col)
                          val () = Array.update (mat, col, Array.sub (mat, piv))
                          val () = Array.update (mat, piv, tmp)
                        in
                          kNeg detAcc
                        end
                      else detAcc
                    val pv = Array.sub (Array.sub (mat, col), col)
                    val pvInv = kInv pv
                    val detPiv = kMul (nextDet, pv)
                    val rowC = Array.sub (mat, col)
                    fun elimRow r =
                      if r >= dim then ()
                      else
                        let
                          val rowR = Array.sub (mat, r)
                          val entry = Array.sub (rowR, col)
                        in
                          if not (kIsZero entry) then
                            let
                              val fac = kMul (entry, pvInv)
                              fun subCol c =
                                if c >= dim then ()
                                else (Array.update (rowR, c, kSub (Array.sub (rowR, c),
                                        kMul (fac, Array.sub (rowC, c))));
                                      subCol (c + 1))
                            in
                              subCol col
                            end
                          else ();
                          elimRow (r + 1)
                        end
                  in
                    elimRow (col + 1);
                    elim (col + 1, detPiv)
                  end
              end
        in
          elim (0, kOne)
        end
      fun evalResAt (cShift : Rational.t, x0 : Rational.t) : Rational.t * Rational.t =
        let
          (* Q(t) = P2(x0 - c*t) = sum_k q_k t^k *)
          val qArr = Array.array (m2 + 1, kZero)
          val () =
            let
              (* Accumulate p_{2,j} * (x0 - c*t)^j using polynomial multiplication in t *)
              val curPow = Array.array (m2 + 1, Rational.zero)
              val () = Array.update (curPow, 0, Rational.one)
              fun loopJ j =
                if j > m2 then ()
                else
                  let
                    val pj = coeffK (a2, b2, j)
                    fun addTerm k =
                      if k > j then ()
                      else
                        let val pk = Array.sub (curPow, k) in
                          Array.update (qArr, k, kAdd (Array.sub (qArr, k),
                            (Rational.* (#1 pj, pk), Rational.* (#2 pj, pk))));
                          addTerm (k + 1)
                        end
                    val () = addTerm 0
                  in
                    if j < m2 then
                      let
                        val negC = Rational.~ cShift
                        fun stepPow k =
                          if k < 0 then ()
                          else
                            let
                              val prev = if k > 0 then Rational.* (negC, Array.sub (curPow, k - 1))
                                         else Rational.zero
                              val self = Rational.* (x0, Array.sub (curPow, k))
                            in
                              Array.update (curPow, k, Rational.+ (prev, self));
                              stepPow (k - 1)
                            end
                      in
                        stepPow (j + 1);
                        loopJ (j + 1)
                      end
                    else ()
                  end
            in
              loopJ 0
            end
          val mat = Array.tabulate (dim, fn r => Array.array (dim, kZero))
          fun fillP1 r =
            if r >= m2 then ()
            else
              let
                val row = Array.sub (mat, r)
                fun fillCol j =
                  if j > m1 then ()
                  else (Array.update (row, r + j, coeffK (a1, b1, m1 - j)); fillCol (j + 1))
              in
                fillCol 0;
                fillP1 (r + 1)
              end
          fun fillQ r =
            if r >= m1 then ()
            else
              let
                val row = Array.sub (mat, m2 + r)
                fun fillCol j =
                  if j > m2 then ()
                  else (Array.update (row, r + j, Array.sub (qArr, m2 - j)); fillCol (j + 1))
              in
                fillCol 0;
                fillQ (r + 1)
              end
        in
          fillP1 0;
          fillQ 0;
          sylDet mat
        end
      fun interpAtPoints (vals : Rational.t vector) : RatPoly.t =
        let
          val nPts = Vector.length vals
          (* Lagrange interpolation at x = 0, 1, ..., m *)
          fun basisPoly (i : int) : RatPoly.t =
            let
              fun mulLin (j, pAcc, denAcc) =
                if j >= nPts then RatPoly.scale (Rational.inv denAcc, pAcc)
                else if j = i then mulLin (j + 1, pAcc, denAcc)
                else
                  let
                    val lin = RatPoly.fromCoeffs (Vector.fromList [
                      Rational.fromInt (~j), Rational.one])
                    val diff = Rational.fromInt (i - j)
                  in
                    mulLin (j + 1, RatPoly.mul (pAcc, lin), Rational.* (denAcc, diff))
                  end
            in
              mulLin (0, RatPoly.one, Rational.one)
            end
          fun sumTerms (i, acc) =
            if i >= nPts then acc
            else
              let val yi = Vector.sub (vals, i) in
                if Rational.isZero yi then sumTerms (i + 1, acc)
                else sumTerms (i + 1, RatPoly.add (acc, RatPoly.scale (yi, basisPoly i)))
              end
        in
          sumTerms (0, RatPoly.zero)
        end
      fun tryShift (cInt : int) : RatPoly.t * RatPoly.t * IntPoly.t =
        let
          val cRat = Rational.fromInt cInt
          val pts = Vector.tabulate (m + 1, fn i => evalResAt (cRat, Rational.fromInt i))
          val aRaw = interpAtPoints (Vector.map #1 pts)
          val bRaw = interpAtPoints (Vector.map #2 pts)
          val lc = (RatPoly.coeff (aRaw, m), RatPoly.coeff (bRaw, m))
          val lcInv = kInv lc
          (* Divide R(x) = aRaw + w*bRaw by lc *)
          val (aMon, bMon) =
            let
              val aCs = Vector.tabulate (m + 1, fn i =>
                #1 (kMul ((RatPoly.coeff (aRaw, i), RatPoly.coeff (bRaw, i)), lcInv)))
              val bCs = Vector.tabulate (m + 1, fn i =>
                #2 (kMul ((RatPoly.coeff (aRaw, i), RatPoly.coeff (bRaw, i)), lcInv)))
            in
              (RatPoly.fromCoeffs aCs, RatPoly.fromCoeffs bCs)
            end
          val pAbs = realPolyNormOverK (d, aMon, bMon)
        in
          if IntPoly.degree pAbs = 2 * m andalso
             IntPoly.degree (IntPoly.gcd (pAbs, IntPoly.deriv pAbs)) = 0 andalso
             PolyFactor.isIrreducibleInt pAbs
          then (aMon, bMon, pAbs)
          else if cInt < 16 then tryShift (cInt + 1)
          else (aMon, bMon, pAbs)
        end
    in
      tryShift 1
    end

  fun starkCyclicFactorRel (bnfK : Bnf.t, d : IntInf.int, fIdl : Ideal.t, bf : ray_group,
                            projIdx : int, projMod : IntInf.int, wantSubfield : bool)
        : IntPoly.t * RatPoly.t * RatPoly.t =
    let
      val k = Bnf.nf bnfK
      val kPol = poly d
      val m = IntInf.toInt projMod
      val archPlus = Vector.fromList [true, false]
      val archZero = Vector.fromList [false, false]
      fun mapEltsToRayGroup (rg : ray_group,
                             elts : (IntInf.int vector * Ideal.t * Nf.elt) vector) : IntInf.int vector vector =
        let
          val cyc = #cyc rg
          val kRank = Vector.length cyc
        in
          if kRank = 0 then Vector.map (fn _ => Vector.fromList []) elts
          else
            let
              val bnfK = #bnfK rg
              val k = Bnf.nf bnfK
              val clGensCop = #clGensCop rg
              val sLen = List.length clGensCop
              val snfU = #snfU rg
              val keptRows = #keptRows rg
              val idlCache : (Ideal.t * (IntInf.int list * Nf.elt)) list ref = ref []
              fun getIdlBeta (idl : Ideal.t) : IntInf.int list * Nf.elt =
                case List.find (fn (i0, _) => i0 = idl) (!idlCache) of
                  SOME (_, res) => res
                | NONE =>
                    let
                      val res =
                        if sLen = 0 then
                          ([], Option.valOf (#generator (Bnf.isPrincipal (bnfK, idl))))
                        else
                          let
                            val {classCoords = cs, generator = genOpt} = Bnf.isPrincipal (bnfK, idl)
                            val cp = ListPair.map (fn ((di, _), ci) =>
                              IntInf.mod (IntInf.- (di, ci), di)) (clGensCop, cs)
                            val betaElt =
                              if List.all (fn c => c = zeroI) cp then Option.valOf genOpt
                              else
                                let
                                  val comb = ListPair.foldl (fn ((_, gCop), c, acc) =>
                                    if c = zeroI then acc
                                    else Ideal.mul (k, acc, Ideal.pow (k, gCop, c))) idl (clGensCop, cp)
                                in
                                  Option.valOf (#generator (Bnf.isPrincipal (bnfK, comb)))
                                end
                          in
                            (cp, betaElt)
                          end
                    in
                      idlCache := (idl, res) :: (!idlCache);
                      res
                    end
            in
              Vector.map (fn (_, idl, elt) =>
                let
                  val (cPrimes, beta) = getIdlBeta idl
                  val fullElt = Nf.eltMul (k, elt, beta)
                  val bLog = Ideal.log (k, fullElt, #bid rg)
                  val rawVec = Vector.fromList (List.map IntInf.~ cPrimes @ bLog)
                  val dim = Vector.length rawVec
                in
                  Vector.tabulate (kRank, fn rIdx =>
                    let
                      val row = Vector.sub (keptRows, rIdx)
                      val modM = Vector.sub (cyc, rIdx)
                      fun dot (j, acc) =
                        if j >= dim then acc
                        else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (snfU, row, j),
                                                                  Vector.sub (rawVec, j))))
                    in
                      IntInf.mod (dot (0, zeroI), modM)
                    end)
                end) elts
            end
        end

      fun mkTryCache (fqFacs : (Nf.prime_ideal * int) list,
                      elts : (IntInf.int vector * Ideal.t * Nf.elt) vector) =
        let
          val cache : ((Nf.prime_ideal * int) list * (ray_group * IntInf.int vector vector)) list ref = ref []
          fun sameFacs ([], []) = true
            | sameFacs ((p1, e1) :: r1, (p2, e2) :: r2) = p1 = p2 andalso e1 = e2 andalso sameFacs (r1, r2)
            | sameFacs _ = false
        in
          fn (tryFacs : (Nf.prime_ideal * int) list) =>
            case List.find (fn (f0, _) => sameFacs (f0, tryFacs)) (!cache) of
              SOME (_, res) => res
            | NONE =>
                let
                  val fTry = idealFromFacs (k, tryFacs)
                  val rgTry = rayClassGroup (bnfK, fTry, archPlus)
                  val imTry = mapEltsToRayGroup (rgTry, elts)
                in
                  cache := (tryFacs, (rgTry, imTry)) :: (!cache);
                  (rgTry, imTry)
                end
        end

      fun findPrimCond (fqFacs : (Nf.prime_ideal * int) list,
                        bplus : ray_group,
                        elts : (IntInf.int vector * Ideal.t * Nf.elt) vector,
                        getTry : (Nf.prime_ideal * int) list -> ray_group * IntInf.int vector vector,
                        evalCharExp : IntInf.int vector * IntInf.int vector -> IntInf.int,
                        ordLcm : IntInf.int,
                        chi : IntInf.int vector) =
        let
          val nPlus = Vector.length elts
          fun refineCond (curFacs, curRG : ray_group, curChi : IntInf.int vector, remPrs) =
            case remPrs of
              [] => (curFacs, curRG, curChi)
            | (pr, e) :: restPrs =>
                let
                  fun tryExp v =
                    if v >= e then refineCond (curFacs, curRG, curChi, restPrs)
                    else
                      let
                        val tryFacs = List.mapPartial (fn (pr2, e2) =>
                          if pr2 = pr then (if v = 0 then NONE else SOME (pr2, v))
                          else SOME (pr2, e2)) curFacs
                        val (rgTry, imTry) = getTry tryFacs
                        val cycT = #cyc rgTry
                        val rT = Vector.length cycT
                        val zeroT = Vector.map (fn _ => zeroI) cycT
                        val okKer =
                          let
                            fun chk i =
                              if i >= nPlus then true
                              else if Vector.sub (imTry, i) = zeroT andalso
                                      evalCharExp (chi, #1 (Vector.sub (elts, i))) <> zeroI then false
                              else chk (i + 1)
                          in
                            chk 0
                          end
                      in
                        if not okKer then tryExp (v + 1)
                        else
                          let
                            val chiT = Vector.tabulate (rT, fn row =>
                              let
                                val unitV = Vector.tabulate (rT, fn c => if c = row then oneI else zeroI)
                                val modRow = Vector.sub (cycT, row)
                                fun findHit i =
                                  if i >= nPlus then zeroI
                                  else if Vector.sub (imTry, i) = unitV then
                                    let val eExp = evalCharExp (chi, #1 (Vector.sub (elts, i))) in
                                      IntInf.mod (IntInf.quot (IntInf.* (eExp, modRow), ordLcm), modRow)
                                    end
                                  else findHit (i + 1)
                              in
                                findHit 0
                              end)
                          in
                            refineCond (tryFacs, rgTry, chiT, restPrs)
                          end
                      end
                in
                  tryExp 0
                end
        in
          refineCond (fqFacs, bplus, chi, fqFacs)
        end
      fun hasNonZeroEuler (fqFacs : (Nf.prime_ideal * int) list,
                           bplus : ray_group,
                           elts : (IntInf.int vector * Ideal.t * Nf.elt) vector,
                           getTry : (Nf.prime_ideal * int) list -> ray_group * IntInf.int vector vector,
                           evalCharExp : IntInf.int vector * IntInf.int vector -> IntInf.int,
                           ordLcm : IntInf.int,
                           chi : IntInf.int vector) : bool =
        let
          val (primFacs, rgPrim, chiPrim) = findPrimCond (fqFacs, bplus, elts, getTry, evalCharExp, ordLcm, chi)
          val droppedPrimes = List.mapPartial (fn (pr, _) =>
            if List.exists (fn (pr2, _) => pr2 = pr) primFacs then NONE else SOME pr) fqFacs
          val cycPrim = #cyc rgPrim
          val rPrim = Vector.length cycPrim
          val lcmPrim = Vector.foldl lcmInf oneI cycPrim
          val wPrim = Vector.tabulate (rPrim, fn i => IntInf.quot (lcmPrim, Vector.sub (cycPrim, i)))
          fun isEulerOneZero (pr : Nf.prime_ideal) : bool =
            let
              val coords = mapIdealToRayGroup (rgPrim, Ideal.fromPrime (k, pr))
              fun sExp (i, acc) =
                if i >= rPrim then IntInf.mod (acc, lcmPrim)
                else sExp (i + 1, IntInf.+ (acc, IntInf.* (IntInf.* (Vector.sub (chiPrim, i),
                  Vector.sub (coords, i)), Vector.sub (wPrim, i))))
            in
              sExp (0, zeroI) = zeroI
            end
        in
          not (List.exists isEulerOneZero droppedPrimes)
        end
      (* Find auxiliary modulus fq = fIdl (or fIdl * q) with |Bplus| = 2*|Bfq| and tau not in 2*S *)
      fun testModulus (fq : Ideal.t) =
        let
          val bfq = rayClassGroup (bnfK, fq, archZero)
          val bplus = rayClassGroup (bnfK, fq, archPlus)
          val nPlus = #order bplus
        in
          if nPlus <> IntInf.* (twoI, #order bfq) orelse IntInf.> (nPlus, IntInf.fromInt 256) then NONE
          else
            let
              val elts = enumerateRayGroup bplus
              val cycP = #cyc bplus
              val nPInt = Vector.length elts
              val imBfq = mapEltsToRayGroup (bfq, elts)
              val imBfAll = mapEltsToRayGroup (bf, elts)
              val imBf = Vector.map (fn c => IntInf.mod (Vector.sub (c, projIdx), projMod)) imBfAll
              val zeroP = Vector.map (fn _ => zeroI) cycP
              val zeroBfq = Vector.map (fn _ => zeroI) (#cyc bfq)
              fun findTau i =
                if i >= nPInt then ~1
                else if Vector.sub (imBfq, i) = zeroBfq andalso #1 (Vector.sub (elts, i)) <> zeroP then i
                else findTau (i + 1)
              val tauIdx = findTau 0
            in
              if tauIdx < 0 then NONE
              else
                let
                  val tauCoords = #1 (Vector.sub (elts, tauIdx))
                  val sIndices =
                    let
                      fun collect (i, acc) =
                        if i >= nPInt then List.rev acc
                        else if Vector.sub (imBf, i) = zeroI then collect (i + 1, i :: acc)
                        else collect (i + 1, acc)
                    in
                      collect (0, [])
                    end
                  (* Check tau not in 2*S *)
                  val tauIn2S = List.exists (fn si =>
                    let val c = #1 (Vector.sub (elts, si)) in
                      addCoordsMod (cycP, c, c) = tauCoords
                    end) sIndices
                in
                  if tauIn2S then NONE
                  else
                    (* Build S_0 of index 2 in S not containing tau: pick character of bplus trivial on S \ {tau}?
                       Better: enumerate small characters of bplus vanishing on tau vs -1 on tau; any character phi
                       of order dividing 2 on S with phi(tau) = -1 defines S_0 = ker(phi|_S)! *)
                    let
                      val sLen = List.length sIndices
                      val r = Vector.length cycP
                      val fqFacsLocal = Ideal.factor (k, fq)
                      val getTry = mkTryCache (fqFacsLocal, elts)
                      val ordLcmP = Vector.foldl lcmInf oneI cycP
                      val wP = Vector.tabulate (r, fn i => IntInf.quot (ordLcmP, Vector.sub (cycP, i)))
                      val halfP = IntInf.quot (ordLcmP, twoI)
                      fun evPhi (phi : IntInf.int vector, c : IntInf.int vector) : IntInf.int =
                        let
                          fun go (i, acc) =
                            if i >= r then IntInf.mod (acc, ordLcmP)
                            else go (i + 1, IntInf.+ (acc, IntInf.* (IntInf.* (Vector.sub (phi, i),
                              Vector.sub (c, i)), Vector.sub (wP, i))))
                        in
                          go (0, zeroI)
                        end
                      fun checkPhiEuler (s0Cands : int list) : bool =
                        let
                          fun enumC (i : int, cur : IntInf.int list list) =
                            if i >= r then List.map (fn lst => Vector.fromList (List.rev lst)) cur
                            else
                              let
                                val ci = IntInf.toInt (Vector.sub (cycP, i))
                                fun addV (v, acc) =
                                  if v >= ci then acc
                                  else addV (v + 1, List.map (fn l => IntInf.fromInt v :: l) cur @ acc)
                              in
                                enumC (i + 1, addV (0, []))
                              end
                          val chars = List.filter (fn chi =>
                            evPhi (chi, tauCoords) = halfP andalso
                            List.all (fn si => evPhi (chi, #1 (Vector.sub (elts, si))) = zeroI) s0Cands)
                            (enumC (0, [[]]))
                        in
                          List.all (fn chi =>
                            hasNonZeroEuler (fqFacsLocal, bplus, elts, getTry, evPhi, ordLcmP, chi)) chars
                        end
                      val s0IndicesOpt =
                        if sLen = 2 then
                          (if checkPhiEuler [] then SOME [] else NONE)
                        else
                          let
                            fun searchPhi (i : int, cur : IntInf.int list) : int list option =
                              if i >= r then
                                let val phi = Vector.fromList (List.rev cur) in
                                  if evPhi (phi, tauCoords) = halfP andalso
                                     List.all (fn si =>
                                       let val v = evPhi (phi, #1 (Vector.sub (elts, si))) in
                                         v = zeroI orelse v = halfP
                                       end) sIndices
                                  then
                                    let
                                      val s0Cands = List.filter (fn si =>
                                        evPhi (phi, #1 (Vector.sub (elts, si))) = zeroI) sIndices
                                    in
                                      if checkPhiEuler s0Cands then SOME s0Cands else NONE
                                    end
                                  else NONE
                                end
                              else
                                let
                                  val ci = IntInf.toInt (Vector.sub (cycP, i))
                                  fun tryV v =
                                    if v >= ci then NONE
                                    else
                                      case searchPhi (i + 1, IntInf.fromInt v :: cur) of
                                        SOME s0 => SOME s0
                                      | NONE => tryV (v + 1)
                                in
                                  tryV 0
                                end
                          in
                            searchPhi (0, [])
                          end
                      (* Representatives for the m cosets of S in bplus *)
                      val repIndices = Vector.tabulate (m, fn cos =>
                        let
                          val cosI = IntInf.fromInt cos
                          fun findR i =
                            if i >= nPInt then 0
                            else if Vector.sub (imBf, i) = cosI then i
                            else findR (i + 1)
                        in
                          findR 0
                        end)
                    in
                      case s0IndicesOpt of
                        NONE => NONE
                      | SOME s0Indices => SOME (fq, bplus, elts, s0Indices, tauIdx, repIndices, sLen)
                    end
                end
            end
        end
      val candQueue : Ideal.t list =
        let
          val fNormOne = Rational.num (Ideal.norm (k, fIdl)) = oneI andalso
                         Rational.den (Ideal.norm (k, fIdl)) = oneI
          val baseList = if fNormOne then [] else [fIdl]
          val primes = Prime.primesInRange (twoI, IntInf.fromInt 97)
          val qCands = List.concat (Vector.foldr (fn (p, acc) =>
            let
              val prs = Ideal.primeDec (k, p, NONE)
              val fFacs = Ideal.factor (k, fIdl)
              val valid = List.filter (fn pr =>
                not (List.exists (fn (pr2, _) => pr2 = pr) fFacs)) prs
            in
              List.map (fn pr => Ideal.mul (k, fIdl, Ideal.fromPrime (k, pr))) valid :: acc
            end) [] primes)
        in
          baseList @ qCands
        end
      val minSLen = 2 * (IntInf.toInt (#order bf) div m)
      val (fq, bplus, elts, s0Indices, tauIdx, repIndices, sLen) =
        let
          fun pickFirst [] =
                MathError.raiseError (MathError.Unsupported, "QuadField",
                  "failed to find Rank-1 Stark auxiliary modulus")
            | pickFirst (fq :: rest) =
                case testModulus fq of
                  SOME res =>
                    if #7 res <= minSLen orelse List.null rest then res
                    else
                      (* Prefer minimal |S| if available among first few candidates *)
                      let
                        fun checkSmall2 (rem, tries) =
                          if tries <= 0 then res
                          else
                            case rem of
                              [] => res
                            | fq2 :: r2 =>
                                case testModulus fq2 of
                                  SOME res2 => if #7 res2 <= minSLen then res2 else checkSmall2 (r2, tries - 1)
                                | NONE => checkSmall2 (r2, tries - 1)
                      in
                        checkSmall2 (rest, 4)
                      end
                | NONE => pickFirst rest
        in
          pickFirst candQueue
        end
      val cycP = #cyc bplus
      val rP = Vector.length cycP
      val nPlus = Vector.length elts
      val ordLcm = Vector.foldl lcmInf oneI cycP
      val weights = Vector.tabulate (rP, fn i => IntInf.quot (ordLcm, Vector.sub (cycP, i)))
      val tauCoords = #1 (Vector.sub (elts, tauIdx))
      fun evalCharExp (chi : IntInf.int vector, coords : IntInf.int vector) : IntInf.int =
        let
          fun sumE (i, acc) =
            if i >= rP then IntInf.mod (acc, ordLcm)
            else sumE (i + 1, IntInf.+ (acc, IntInf.* (IntInf.* (Vector.sub (chi, i), Vector.sub (coords, i)),
                                                       Vector.sub (weights, i))))
        in
          sumE (0, zeroI)
        end
      val halfOrd = IntInf.quot (ordLcm, twoI)
      (* Enumerate all characters of bplus trivial on S0 and = -1 on tau *)
      val allChars =
        let
          fun enumC (i : int, cur : IntInf.int list list) =
            if i >= rP then List.map (fn lst => Vector.fromList (List.rev lst)) cur
            else
              let
                val ci = IntInf.toInt (Vector.sub (cycP, i))
                fun addV (v, acc) =
                  if v >= ci then acc
                  else addV (v + 1, List.map (fn l => IntInf.fromInt v :: l) cur @ acc)
              in
                enumC (i + 1, addV (0, []))
              end
          val raw = enumC (0, [[]])
        in
          List.filter (fn chi =>
            evalCharExp (chi, tauCoords) = halfOrd andalso
            List.all (fn si => evalCharExp (chi, #1 (Vector.sub (elts, si))) = zeroI) s0Indices) raw
        end
      (* Pair characters {chi, -chi} so LSeries is called once per conjugate pair *)
      fun conjChi (chi : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (rP, fn i =>
          let val ci = Vector.sub (cycP, i) in
            IntInf.mod (IntInf.- (ci, Vector.sub (chi, i)), ci)
          end)
      fun groupPairs ([], acc) = List.rev acc
        | groupPairs (chi :: rest, acc) =
            let
              val cBar = conjChi chi
              val isSelf = (chi = cBar)
              val rem = if isSelf then rest else List.filter (fn x => x <> cBar) rest
            in
              groupPairs (rem, (chi, not isSelf) :: acc)
            end
      val charPairs = groupPairs (allChars, [])
      val fqFacs = Ideal.factor (k, fq)
      val getTryFinal = mkTryCache (fqFacs, elts)
      val nFq = Rational.num (Ideal.norm (k, fq))
      val primeBplusCacheRef : (int * IntInf.int vector) list option array ref =
        ref (Array.array (1, NONE))

      fun computeA1 (wp : int) : RealBall.t vector =
        let
          val mInt = IntInf.toInt ordLcm
          val twoPi = RealConst.tau wp
          val rootsU = Vector.tabulate (mInt, fn j =>
            if j = 0 then ComplexBall.one
            else
              let val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp
                (Rational.make (IntInf.fromInt j, ordLcm))) in
                ComplexElem.exp wp (ComplexBall.rect (RealBall.zero, ang))
              end)
          val aSums = Array.array (m, ComplexBall.zero)
          val () = List.app (fn (chi, hasDual) =>
            let
              val (primFacs, rgPrim, chiPrim) = findPrimCond (fqFacs, bplus, elts, getTryFinal, evalCharExp, ordLcm, chi)
              val fPrim = idealFromFacs (k, primFacs)
              (* Euler factors for primes pr | fq not dividing fPrim *)
              val droppedPrimes = List.mapPartial (fn (pr, _) =>
                if List.exists (fn (pr2, _) => pr2 = pr) primFacs then NONE else SOME pr) fqFacs
              val cycPrim = #cyc rgPrim
              val rPrim = Vector.length cycPrim
              val lcmPrim = Vector.foldl lcmInf oneI cycPrim
              val wPrim = Vector.tabulate (rPrim, fn i => IntInf.quot (lcmPrim, Vector.sub (cycPrim, i)))
              fun evalPrim (idl : Ideal.t) : ComplexBall.t =
                let
                  val coords = mapIdealToRayGroup (rgPrim, idl)
                  fun sExp (i, acc) =
                    if i >= rPrim then IntInf.mod (acc, lcmPrim)
                    else sExp (i + 1, IntInf.+ (acc, IntInf.* (IntInf.* (Vector.sub (chiPrim, i),
                      Vector.sub (coords, i)), Vector.sub (wPrim, i))))
                  val eVal = sExp (0, zeroI)
                  val idx = IntInf.toInt (IntInf.quot (IntInf.* (eVal, ordLcm), lcmPrim))
                in
                  Vector.sub (rootsU, idx)
                end
              val eulerFac = List.foldl (fn (pr, acc) =>
                let val cp = evalPrim (Ideal.fromPrime (k, pr)) in
                  ComplexBall.mul wp (acc, ComplexBall.sub wp (ComplexBall.one, cp))
                end) ComplexBall.one droppedPrimes
            in
              if ComplexBall.isZero eulerFac then ()
              else
                let
                  val ldPrim = heckeLDerivAt0 (wp, d, k, fPrim, rgPrim, chiPrim,
                    bplus, chi, nFq, primeBplusCacheRef)
                  val ld = ComplexBall.mul wp (ldPrim, eulerFac)
                  fun addCoset (ri : int) : unit =
                    if ri >= m then ()
                    else
                      let
                        val repCoords = #1 (Vector.sub (elts, Vector.sub (repIndices, ri)))
                        val eIdx = IntInf.toInt (evalCharExp (chi, repCoords))
                        val chiBar = Vector.sub (rootsU, (mInt - eIdx) mod mInt)
                        val term = ComplexBall.mul wp (chiBar, ld)
                        val contrib =
                          if hasDual then ComplexBall.fromRealBall (RealBall.mul2Exp (ComplexBall.re term, oneI))
                          else term
                      in
                        Array.update (aSums, ri, ComplexBall.add wp (Array.sub (aSums, ri), contrib));
                        addCoset (ri + 1)
                      end
                in
                  addCoset 0
                end
            end) charPairs
          val scale = RealBall.fromRational wp (Rational.make (oneI, IntInf.fromInt (2 * m)))
        in
          Vector.tabulate (m, fn ri =>
            RealBall.mul wp (ComplexBall.re (Array.sub (aSums, ri)), scale))
        end

      val a1Init = computeA1 192
      val maxA = Vector.foldl (fn (a, acc) =>
        Real.max (acc, Real.abs (RealBall.toReal a))) 1.0 a1Init
      val precBase = 192
      fun tryRecognizeAt (wp : int, a1V : RealBall.t vector) =
        let
          val uPos = Vector.map (fn a =>
            let
              val ex = RealElem.exp wp a
            in
              RealBall.add wp (ex, RealBall.inv wp ex)
            end) a1V
          val vR = Vector.map (fn u => RealBall.sqr wp u) uPos
          fun isDist (vec : RealBall.t vector) =
            let
              fun chk (i, j) =
                if i >= m then true
                else if j >= m then chk (i + 1, i + 2)
                else if RealBall.overlaps (Vector.sub (vec, i), Vector.sub (vec, j)) then false
                else chk (i, j + 1)
            in
              chk (0, 1)
            end
          val kR = Nf.roots (Nf.newPrec (Bnf.nf bnfK, wp))
          val w0L = ComplexBall.re (Vector.sub (kR, 0))
          val w1L = ComplexBall.re (Vector.sub (kR, 1))
          fun recPoly (roots : RealBall.t vector) =
            let
              val cVec = List.foldl (fn (r, acc) =>
                let val deg = Vector.length acc in
                  Vector.tabulate (deg + 1, fn i =>
                    let
                      val cPrev = if i > 0 then Vector.sub (acc, i - 1) else RealBall.zero
                      val cSelf = if i < deg then RealBall.mul wp (RealBall.neg r, Vector.sub (acc, i))
                                  else RealBall.zero
                    in
                      RealBall.add wp (cPrev, cSelf)
                    end)
                end) (Vector.fromList [RealBall.one]) (Vector.foldr op:: [] roots)
              fun collect (j, aAcc, bAcc) =
                if j > m then
                  SOME (RatPoly.fromCoeffs (Vector.fromList (List.rev aAcc)),
                        RatPoly.fromCoeffs (Vector.fromList (List.rev bAcc)),
                        cVec)
                else
                  case lllLindep2 (wp, Vector.sub (cVec, j), w0L) of
                    NONE => NONE
                  | SOME (s0, cA, cB) =>
                      collect (j + 1, Rational.make (cA, s0) :: aAcc, Rational.make (cB, s0) :: bAcc)
            in
              collect (0, [], [])
            end
          val tryUPos =
            if isDist uPos then
              (case recPoly uPos of
                 SOME (ap, bp, _) => SOME (wp, w0L, w1L, ap, bp, uPos)
               | NONE => NONE)
            else NONE
        in
          case tryUPos of
            SOME res => SOME res
          | NONE =>
              let
                val maskOpt =
                  if m > 6 then NONE
                  else
                    let
                      val nMasks = IntInf.toInt (IntInf.<< (oneI, Word.fromInt (m - 1)))
                      fun tryMask mask =
                        if mask >= nMasks then NONE
                        else
                          let
                            val sRoots = Vector.tabulate (m, fn i =>
                              if i = 0 then Vector.sub (uPos, 0)
                              else if (mask div (IntInf.toInt (powInf (twoI, i - 1)))) mod 2 = 1 then
                                RealBall.neg (Vector.sub (uPos, i))
                              else Vector.sub (uPos, i))
                            val sSum = Vector.foldl (fn (r, s) => RealBall.add wp (s, r)) RealBall.zero sRoots
                          in
                            case lllLindep2 (wp, RealBall.neg sSum, w0L) of
                              NONE => tryMask (mask + 1)
                            | SOME _ =>
                                (case recPoly sRoots of
                                   SOME (ap, bp, _) => SOME (wp, w0L, w1L, ap, bp, sRoots)
                                 | NONE => tryMask (mask + 1))
                          end
                    in
                      tryMask 1
                    end
              in
                case maskOpt of
                  SOME res => SOME res
                | NONE =>
                    if isDist vR then
                      (case recPoly vR of
                         SOME (ap, bp, _) => SOME (wp, w0L, w1L, ap, bp, vR)
                       | NONE => NONE)
                    else NONE
              end
        end
      val (precUse, _, w1, aPoly, bPoly, usedRoots) =
        case tryRecognizeAt (precBase, a1Init) of
          SOME res => res
        | NONE =>
            let
              val aBits =
                if Real.isFinite maxA andalso maxA > 0.0 andalso maxA < 1000.0 then
                  5 * m * Real.ceil maxA
                else 256
              val precHigh = Int.min (2048, Int.max (320, 160 + aBits))
              val a1High = computeA1 precHigh
            in
              case tryRecognizeAt (precHigh, a1High) of
                SOME res => res
              | NONE =>
                  MathError.raiseError (MathError.Precision, "QuadField",
                    "failed to recognize Stark class polynomial over O_K")
            end
      fun compositumDeg (p1 : IntPoly.t, p2 : IntPoly.t) : int =
        IntPoly.degree (#poly (List.hd (Nf.compositum (p1, p2))))
      fun getPAbsGood () =
        let
          val pAbsRaw = realPolyNormOverK (d, aPoly, bPoly)
        in
          if IntPoly.degree pAbsRaw = 2 * m andalso PolyFactor.isIrreducibleInt pAbsRaw then pAbsRaw
          else
            let val (_, facsAbs) = PolyFactor.factorIntPoly pAbsRaw in
              case List.find (fn (f, _) =>
                     IntPoly.degree f >= m andalso compositumDeg (kPol, f) = 2 * m) facsAbs of
                SOME (f, _) => f
              | NONE => pAbsRaw
            end
        end
    in
      if not wantSubfield then
        (fastReducePoly (getPAbsGood ()), aPoly, bPoly)
      else
        (* Recover degree-m subfield over Q via v_i + w_{\pi(i)} when m <= 6, else Nf.subfields *)
        let
          val p2Coeffs = Vector.tabulate (m + 1, fn i =>
            RealBall.add precUse (RealBall.fromRational precUse (RatPoly.coeff (aPoly, i)),
              RealBall.mul precUse (w1, RealBall.fromRational precUse (RatPoly.coeff (bPoly, i)))))
          val wRoots = Vector.fromList (realRootsRealPoly (precUse, p2Coeffs))
          fun tryPairings () : IntPoly.t option =
            if m > 6 orelse Vector.length wRoots <> m then NONE
            else
              let
                val used = Array.array (m, false)
                val perm = Array.array (m, 0)
                val foundRef : IntPoly.t option ref = ref NONE
                fun testPerm () =
                  let
                    val tolShift = Word.fromInt (Int.max (36, precUse div 3))
                    val tol = RealBall.fromRational precUse (Rational.make (oneI, IntInf.<< (oneI, tolShift)))
                    val zs = List.tabulate (m, fn i =>
                      RealBall.add precUse (Vector.sub (usedRoots, i),
                                            Vector.sub (wRoots, Array.sub (perm, i))))
                    val prodZ = List.foldl (fn (z, acc) => RealBall.mul precUse (acc, z)) RealBall.one zs
                    val prodRound = BigFloat.roundInt (RealBall.mid prodZ)
                    val prodDiff = RealBall.abs (RealBall.sub precUse (prodZ, RealBall.fromIntInf prodRound))
                  in
                    if not (RealBall.isFinite prodZ) orelse not (RealBall.provablyLt (prodDiff, tol)) then ()
                    else
                      let
                        val cPoly = List.foldl (fn (r, acc) =>
                          let val deg = Vector.length acc in
                            Vector.tabulate (deg + 1, fn i =>
                              let
                                val cPrev = if i > 0 then Vector.sub (acc, i - 1) else RealBall.zero
                                val cSelf = if i < deg then RealBall.mul precUse (RealBall.neg r, Vector.sub (acc, i))
                                            else RealBall.zero
                              in
                                RealBall.add precUse (cPrev, cSelf)
                              end)
                          end) (Vector.fromList [RealBall.one]) zs
                        fun toIntCoeffs (i, acc) =
                          if i > m then SOME (IntPoly.fromCoeffs (Vector.fromList (List.rev acc)))
                          else
                            let
                              val ci = Vector.sub (cPoly, i)
                              val r = BigFloat.roundInt (RealBall.mid ci)
                              val diff = RealBall.abs (RealBall.sub precUse (ci, RealBall.fromIntInf r))
                            in
                              if RealBall.isFinite ci andalso RealBall.provablyLt (diff, tol) then
                                toIntCoeffs (i + 1, r :: acc)
                              else NONE
                            end
                      in
                        case toIntCoeffs (0, []) of
                          NONE => ()
                        | SOME pCand =>
                            if PolyFactor.isIrreducibleInt pCand then
                              let val pRed = fastReducePoly pCand in
                                if compositumDeg (kPol, pRed) = 2 * m then
                                  foundRef := SOME pRed
                                else ()
                              end
                            else ()
                      end
                  end
                fun search idx =
                  if Option.isSome (!foundRef) then ()
                  else if idx >= m then testPerm ()
                  else
                    let
                      fun loopJ j =
                        if j >= m orelse Option.isSome (!foundRef) then ()
                        else if Array.sub (used, j) then loopJ (j + 1)
                        else
                          (Array.update (used, j, true);
                           Array.update (perm, idx, j);
                           search (idx + 1);
                           Array.update (used, j, false);
                           loopJ (j + 1))
                    in
                      loopJ 0
                    end
              in
                search 0;
                !foundRef
              end
        in
          case tryPairings () of
            SOME sf => (sf, aPoly, bPoly)
          | NONE =>
              let
                val pAbsGood = getPAbsGood ()
                val redAbs = fastReducePoly pAbsGood
                val kAbs = Nf.init {poly = redAbs, prec = 64, partialMaxOrder = true}
                val subs = Nf.subfields (kAbs, SOME m)
              in
                case List.find (fn (sf, _) =>
                       IntPoly.degree sf = m andalso compositumDeg (kPol, sf) = 2 * m) subs of
                  SOME (sf, _) => (#1 (Nf.polRedBest sf), aPoly, bPoly)
                | NONE => (redAbs, aPoly, bPoly)
              end
        end
    end

  fun starkCyclicFactor (bnfK : Bnf.t, d : IntInf.int, fIdl : Ideal.t, bf : ray_group,
                         projIdx : int, projMod : IntInf.int, wantSubfield : bool) : IntPoly.t =
    #1 (starkCyclicFactorRel (bnfK, d, fIdl, bf, projIdx, projMod, wantSubfield))

  fun primaryCyclicFactors (cyc : IntInf.int vector) : (int * IntInf.int) list =
    let
      fun collect (i, acc) =
        if i >= Vector.length cyc then List.rev acc
        else
          let
            val ci = Vector.sub (cyc, i)
            val {factors, ...} = FactorInt.factorInt ci
            val pPows = List.map (fn (p, e) => (i, powInf (p, e))) factors
          in
            collect (i + 1, List.revAppend (pPows, acc))
          end
    in
      collect (0, [])
    end

  (* ---- Hilbert class field: hilbert ---- *)

  fun hilbert (d : IntInf.int) : IntPoly.t =
    let
      val () = checkValidDisc ("QuadField.hilbert", d)
      val () =
        if not (ArithFn.isFundamental d) then
          MathError.raiseError (MathError.Domain, "QuadField.hilbert",
            "discriminant must be fundamental")
        else ()
      val h = Qfb.classNo d
    in
      if h = oneI then IntPoly.x
      else if IntInf.< (d, zeroI) then
        (* Imaginary quadratic: Hilbert class polynomial via Weber f(tau) and j(tau), then polRedBest *)
        let
          val forms = enumNegReduced d
          val sumInvA = List.foldl (fn (q, acc) =>
            let val (a, _, _) = Qfb.coeffs q in
              acc + 1.0 / Real.fromLargeInt (IntInf.toLarge a)
            end) 0.0 forms
          val sqrtAbsD = Math.sqrt (Real.fromLargeInt (IntInf.toLarge (IntInf.~ d)))
          val rawEst = 3.14159265359 * sqrtAbsD * sumInvA / 0.69314718
          val estBits =
            if Real.isFinite rawEst andalso rawEst > 0.0 andalso rawEst < 8192.0 then
              Int.max (192, Real.ceil rawEst + 128)
            else 512
          fun computeAt wp =
            let
              val sqrtD = ComplexBall.rect (RealBall.zero, RealBall.sqrt wp (RealBall.fromIntInf (IntInf.~ d)))
              val sixteen = ComplexBall.fromInt 16
              val jVals = List.map (fn q =>
                let
                  val (a, b, _) = Qfb.coeffs q
                  val tau = ComplexBall.divide wp
                    (ComplexBall.add wp (ComplexBall.fromIntInf (IntInf.~ b), sqrtD),
                     ComplexBall.fromIntInf (IntInf.* (twoI, a)))
                  val f = SpecialBall.weber wp (0, tau)
                  val f24 = ComplexBall.powInt wp (f, IntInf.fromInt 24)
                  val num = ComplexBall.powInt wp (ComplexBall.sub wp (f24, sixteen), threeI)
                in
                  ComplexBall.divide wp (num, f24)
                end) forms
              val cPoly = complexPolyFromRoots (wp, jVals)
            in
              case roundComplexIntPoly cPoly of
                SOME pInt => #1 (Nf.polRedBest pInt)
              | NONE =>
                  if wp >= 8192 then
                    MathError.raiseError (MathError.Precision, "QuadField.hilbert",
                      "failed to round Hilbert class polynomial")
                  else computeAt (wp * 2)
            end
        in
          computeAt estBits
        end
      else
        (* Real quadratic d > 0: exact Gauss wide genus field when h = 2^g, otherwise Rank-1 Stark + LSeries *)
        let
          (* Decompose fundamental discriminant d > 0 into prime discriminants p_1*, ..., p_t* *)
          val wideGenusGens : IntInf.int list =
            let
              val {factors = dFacs, ...} = FactorInt.factorInt d
              fun splitOdd ([], posAcc, negAcc, oddProd) =
                    (List.rev posAcc, List.rev negAcc, oddProd)
                | splitOdd ((p, _) :: rest, posAcc, negAcc, oddProd) =
                    if p = twoI then splitOdd (rest, posAcc, negAcc, oddProd)
                    else if IntInf.mod (p, fourI) = oneI then
                      splitOdd (rest, p :: posAcc, negAcc, IntInf.* (oddProd, p))
                    else
                      let val ps = IntInf.~ p in
                        splitOdd (rest, posAcc, ps :: negAcc, IntInf.* (oddProd, ps))
                      end
              val (posOdd, negOdd, oddProd) = splitOdd (dFacs, [], [], oneI)
              val twoStar = IntInf.quot (d, oddProd)
              val pos = if IntInf.> (twoStar, oneI) then twoStar :: posOdd else posOdd
              val neg = if IntInf.< (twoStar, zeroI) then twoStar :: negOdd else negOdd
              val allRealGens =
                case neg of
                  [] => pos
                | n0 :: restNeg => pos @ List.map (fn nj => IntInf.* (n0, nj)) restNeg
              fun dropLast [] = []
                | dropLast [_] = []
                | dropLast (x :: xs) = x :: dropLast xs
            in
              dropLast allRealGens
            end
          val wideGenusDeg = powInf (twoI, List.length wideGenusGens)
          fun mergePolList (pols : IntPoly.t list) : IntPoly.t =
            case pols of
              [] => IntPoly.x
            | [p0] => p0
            | p0 :: rest =>
                let
                  fun mergePols (pNext, pAcc) =
                    let val cs = Nf.compositum (pAcc, pNext) in
                      #poly (List.hd cs)
                    end
                  val merged = List.foldl mergePols p0 rest
                in
                  #1 (Nf.polRedBest (shrinkPolyCoeffs merged))
                end
        in
          if h = wideGenusDeg then
            mergePolList (List.map poly wideGenusGens)
          else
            let
              val bnfK = Bnf.init {poly = poly d, prec = 128, tech = NONE}
              val k = Bnf.nf bnfK
              val idOne = Ideal.fromInt (k, oneI)
              val bCl = rayClassGroup (bnfK, idOne, Vector.fromList [false, false])
              val cycVec = #cyc bCl
              val primFactors = primaryCyclicFactors cycVec
              val uniqueC2Genus = (IntInf.rem (h, fourI) <> zeroI) andalso (List.length wideGenusGens = 1)
              fun buildFactor (cIdx : int, pPow : IntInf.int) : IntPoly.t =
                if pPow = twoI andalso uniqueC2Genus then
                  poly (List.hd wideGenusGens)
                else
                  starkCyclicFactor (bnfK, d, idOne, bCl, cIdx, pPow, true)
            in
              mergePolList (List.map buildFactor primFactors)
            end
        end
    end

  (* ---- Ray class field: ray ---- *)

  fun rayClassSize (bnfK : Bnf.t, f : IntInf.int, archMask : bool vector) : IntInf.int =
    let
      val k = Bnf.nf bnfK
      val {group = clGrp, ...} = Bnf.classGroup bnfK
      val h = AbelianGroup.order clGrp
      val fIdl = Ideal.fromInt (k, f)
      val bid = Ideal.star (k, (fIdl, archMask))
      val bidOrd = AbelianGroup.order (Ideal.bidGroup bid)
      val allUnits = #2 (Bnf.torsionUnit bnfK) :: Bnf.fundUnits bnfK
      val bidCyc = AbelianGroup.invariants (Ideal.bidGroup bid)
      val bLen = List.length bidCyc
    in
      if bLen = 0 then h
      else
        let
          val uLogs = List.map (fn u => Ideal.log (k, u, bid)) allUnits
          val nCols = List.length uLogs + bLen
          val mat = IntMat.tabulate (bLen, nCols, fn (i, j) =>
            if j < List.length uLogs then List.nth (List.nth (uLogs, j), i)
            else if j - List.length uLogs = i then List.nth (bidCyc, i)
            else zeroI)
          val hMat = IntMat.colHnf mat
          fun prodDiag (i, acc) =
            if i >= bLen then acc
            else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (hMat, i, i)))
          val cokerOrd = prodDiag (0, oneI)
        in
          IntInf.* (h, cokerOrd)
        end
    end

  fun ray (d : IntInf.int, conductor : IntInf.int) : IntPoly.t =
    let
      val () = checkValidDisc ("QuadField.ray", d)
      val () =
        if not (ArithFn.isFundamental d) then
          MathError.raiseError (MathError.Domain, "QuadField.ray",
            "discriminant must be fundamental")
        else ()
      val () =
        if IntInf.<= (conductor, zeroI) then
          MathError.raiseError (MathError.Domain, "QuadField.ray",
            "conductor must be >= 1")
        else ()
    in
      if conductor = oneI then hilbert d
      else
        let
          val kPol = poly d
          val bnfK = Bnf.init {poly = kPol, prec = 128, tech = NONE}
          val k = Bnf.nf bnfK
          val (r1, _) = Nf.sign k
          val falseMask = Vector.tabulate (r1, fn _ => false)
          val hf = rayClassSize (bnfK, conductor, falseMask)
        in
          if hf = oneI then IntPoly.x
          else if IntInf.< (d, zeroI) then
            (* Imaginary quadratic CM ray class field via Weierstrass Weber invariant h(z; tau) *)
            let
              val () =
                if IntInf.> (conductor, IntInf.fromInt 500) orelse IntInf.> (hf, IntInf.fromInt 256) then
                  MathError.raiseError (MathError.Budget, "QuadField.ray",
                    "ray class field conductor or degree exceeds budget")
                else ()
              val forms = enumNegReduced d
              val fInt = IntInf.toInt conductor
              val dFour = IntInf.fromInt ~4
              val dThree = IntInf.fromInt ~3
              val wpInit = Int.max (256, 128 + 32 * IntInf.toInt hf)
              (* Replace any form (a, b, c) with gcd(a, conductor) > 1 by an equivalent form with gcd(a', f) = 1 *)
              fun makeCoprimeForm (q : Qfb.t) : IntInf.int * IntInf.int * IntInf.int =
                let val (a, b, c) = Qfb.coeffs q in
                  if FactorInt.gcd (a, conductor) = oneI then (a, b, c)
                  else
                    let
                      fun search (x : int, y : int) =
                        let
                          val xI = IntInf.fromInt x
                          val yI = IntInf.fromInt y
                        in
                          if FactorInt.gcd (xI, yI) = oneI then
                            let val aNew = Qfb.eval (q, xI, yI) in
                              if FactorInt.gcd (aNew, conductor) = oneI then
                                let
                                  val {u = s, v = t, ...} = FactorInt.gcdExt (xI, yI)
                                  val p0 = IntInf.~ t
                                  val q0 = s
                                  (* Matrix [[x, p0], [y, q0]] in SL_2(Z) transforms q to (aNew, bNew, cNew) *)
                                  val bNew = IntInf.+ (IntInf.* (twoI, IntInf.* (a, IntInf.* (xI, p0))),
                                               IntInf.+ (IntInf.* (b, IntInf.+ (IntInf.* (xI, q0), IntInf.* (yI, p0))),
                                                         IntInf.* (twoI, IntInf.* (c, IntInf.* (yI, q0)))))
                                  val cNew = IntInf.quot (IntInf.- (IntInf.* (bNew, bNew), d), IntInf.* (fourI, aNew))
                                in
                                  (aNew, bNew, cNew)
                                end
                              else if y < 20 then search (x, y + 1)
                              else search (x + 1, 1)
                            end
                          else if y < 20 then search (x, y + 1)
                          else search (x + 1, 1)
                        end
                    in
                      search (0, 1)
                    end
                end
              val coprimeForms = List.map makeCoprimeForm forms
              fun computeAt (wp : int, mixJ : int) : IntPoly.t =
                let
                  val sqrtD = ComplexBall.rect (RealBall.zero, RealBall.sqrt wp (RealBall.fromIntInf (IntInf.~ d)))
                  val ptsRaw = List.concat (List.map (fn (a, b, c) =>
                    let
                      val tau = ComplexBall.divide wp
                        (ComplexBall.add wp (ComplexBall.fromIntInf (IntInf.~ b), sqrtD),
                         ComplexBall.fromIntInf (IntInf.* (twoI, a)))
                      val {g2, g3, delta} = SpecialBall.weierstrassInvariants wp tau
                      val jVal =
                        if mixJ = 0 then ComplexBall.zero
                        else ComplexBall.divide wp (ComplexBall.mul wp (ComplexBall.fromInt 1728,
                          ComplexBall.powInt wp (g2, threeI)), delta)
                      fun loopU (u, accU) =
                        if u >= fInt then accU
                        else
                          let
                            val uI = IntInf.fromInt u
                            fun loopV (v, accV) =
                              if v >= fInt then accV
                              else
                                let
                                  val vI = IntInf.fromInt v
                                  val normUV = IntInf.- (IntInf.+ (IntInf.* (a, IntInf.* (uI, uI)),
                                                                   IntInf.* (c, IntInf.* (vI, vI))),
                                                         IntInf.* (b, IntInf.* (uI, vI)))
                                in
                                  if FactorInt.gcd (normUV, conductor) <> oneI then loopV (v + 1, accV)
                                  else
                                    let
                                      val z = ComplexBall.divide wp
                                        (ComplexBall.add wp (ComplexBall.fromIntInf uI,
                                          ComplexBall.mul wp (ComplexBall.fromIntInf vI, tau)),
                                         ComplexBall.fromInt fInt)
                                      val wpZ = SpecialBall.weierstrassP wp (z, tau)
                                      val hVal =
                                        if d = dFour then
                                          ComplexBall.mul wp (ComplexBall.divide wp (ComplexBall.sqr wp g2, delta),
                                                              ComplexBall.sqr wp wpZ)
                                        else if d = dThree then
                                          ComplexBall.mul wp (ComplexBall.divide wp (g3, delta),
                                                              ComplexBall.powInt wp (wpZ, threeI))
                                        else
                                          ComplexBall.mul wp (ComplexBall.divide wp (ComplexBall.mul wp (g2, g3), delta),
                                                              wpZ)
                                      val valPt =
                                        if mixJ = 0 then hVal
                                        else ComplexBall.add wp (hVal, ComplexBall.mul wp (ComplexBall.fromInt mixJ, jVal))
                                    in
                                      loopV (v + 1, valPt :: accV)
                                    end
                                end
                          in
                            loopU (u + 1, loopV (0, accU))
                          end
                    in
                      loopU (0, [])
                    end) coprimeForms)
                  (* Deduplicate overlapping ComplexBalls *)
                  fun dedup ([], acc) = List.rev acc
                    | dedup (z :: rest, acc) =
                        if List.exists (fn w => ComplexBall.overlaps (z, w)) acc then dedup (rest, acc)
                        else dedup (rest, z :: acc)
                  val uniqPts = dedup (ptsRaw, [])
                  val hfInt = IntInf.toInt hf
                in
                  if List.length uniqPts < hfInt andalso mixJ < 5 then
                    computeAt (wp, mixJ + 1)
                  else
                    let
                      val cPoly = complexPolyFromRoots (wp, uniqPts)
                      val maxDen = IntInf.* (powInf (conductor, 12), IntInf.<< (oneI, 0w64))
                    in
                      case roundComplexRatPoly (wp, cPoly, maxDen, uniqPts) of
                        NONE =>
                          if wp >= 4096 then
                            MathError.raiseError (MathError.Precision, "QuadField.ray",
                              "failed to recover rational ray class polynomial")
                          else computeAt (wp * 2, mixJ)
                      | SOME rPoly =>
                          let
                            val (pInt, _) = RatPoly.clearDenom rPoly
                            val (_, facs) = PolyFactor.factorIntPoly pInt
                            fun reduceSmall fac =
                              let val shrunk = shrinkPolyCoeffs fac in
                                if IntPoly.degree shrunk <= 6 then #1 (Nf.polRedAbs shrunk)
                                else #1 (Nf.polRedBest shrunk)
                              end
                            fun pickFactor [] = reduceSmall pInt
                              | pickFactor ((fac, _) :: rest) =
                                  let val df = IntPoly.degree fac in
                                    if df = hfInt orelse df = 2 * hfInt then reduceSmall fac
                                    else pickFactor rest
                                  end
                          in
                            pickFactor facs
                          end
                    end
                end
            in
              computeAt (wpInit, 0)
            end
          else
            (* Real quadratic d > 0: cyclotomic fast path when exact, otherwise Rank-1 Stark + LSeries *)
            let
              val () =
                if IntInf.> (hf, IntInf.fromInt 256) then
                  MathError.raiseError (MathError.Budget, "QuadField.ray",
                    "ray class field degree exceeds budget")
                else ()
              val hfInt = IntInf.toInt hf
              val cycSubPols =
                if IntInf.<= (conductor, twoI) orelse IntInf.> (conductor, IntInf.fromInt 1000000) then []
                else
                  let
                    val phiDeg = IntInf.toInt (ArithFn.eulerPhi conductor)
                    val gDeg = IntInf.toInt (gcdInf (IntInf.fromInt phiDeg, hf))
                    val divs = FactorInt.divisors (IntInf.fromInt gDeg)
                    val candDegs = Vector.foldr (fn (dv, acc) =>
                      let val di = IntInf.toInt dv in
                        if di >= 2 then di :: acc else acc
                      end) [] divs
                    fun collectForDeg (dSub : int) : IntPoly.t list =
                      let val sps = SpecialPoly.subcyclo (conductor, dSub) in
                        List.filter (fn sp =>
                          PolyFactor.sturmCount (RatPoly.fromIntPoly sp, NONE) = dSub) sps
                      end
                  in
                    List.concat (List.map collectForDeg candDegs)
                  end
              fun compositumDeg (p1 : IntPoly.t, p2 : IntPoly.t) : int =
                IntPoly.degree (#poly (List.hd (Nf.compositum (p1, p2))))
              val bestCycOpt =
                List.find (fn sp =>
                  IntPoly.degree sp = hfInt andalso compositumDeg (kPol, sp) = 2 * hfInt) cycSubPols
            in
              case bestCycOpt of
                SOME polRes => #1 (Nf.polRedBest polRes)
              | NONE =>
                  let
                    val fIdl = Ideal.fromInt (k, conductor)
                    val bf = rayClassGroup (bnfK, fIdl, Vector.fromList [false, false])
                    val primFactors = primaryCyclicFactors (#cyc bf)
                    val partRels = List.map (fn (cIdx, pPow) =>
                      starkCyclicFactorRel (bnfK, d, fIdl, bf, cIdx, pPow, false)) primFactors
                    fun mergeRels ([], (pAcc, _, _)) = pAcc
                      | mergeRels ((p, a2, b2) :: rest, (_, a1, b1)) =
                          let
                            val (aM, bM, pAbsM) = polyRelCompositum (d, a1, b1, a2, b2)
                          in
                            mergeRels (rest, (fastReducePoly pAbsM, aM, bM))
                          end
                  in
                    case partRels of
                      [] => IntPoly.x
                    | r0 :: rest => mergeRels (rest, r0)
                  end
            end
        end
    end
end
