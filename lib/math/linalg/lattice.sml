(* Lattice reduction (exact and Gram LLL), integer relation detection
   (`linDep`, `algDep`), Fincke-Pohst short/closest vector enumeration
   (`qfMinim`, `qfCvp`, `qfRep`, `forQfVec`), Plesken-Souvignier lattice
   automorphisms and isomorphisms (`qfAuto`, `qfAutoExport`, `qfIsomInit`,
   `qfIsom`, `qfOrbits`), and perfection rank (`qfPerfection`).

   Implements: LATTICE *)

structure Lattice :> LATTICE =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val negOneI : IntInf.int = IntInf.fromInt ~1

  (* ---- Types ---- *)

  type fp_key = (IntInf.int * IntInf.int) * int

  type isom_data = {
    dim : int,
    origGram : IntMat.t,
    lllU : IntMat.t,
    redGram : IntMat.t,
    detGram : IntInf.int,
    snfGram : IntInf.int vector,
    maxNorm : IntInf.int,
    vecs : IntInf.int vector array,
    gProd : IntInf.int array array,
    fps : fp_key list array,
    baseIdx : int array,
    adjBase : IntMat.t,
    detBase : IntInf.int
  }

  type minim_result = {
    count : IntInf.int,
    maxNorm : Rational.t,
    vectors : IntInf.int vector list
  }

  type cvp_result = {
    count : IntInf.int,
    maxDist : RealBall.t,
    vectors : IntInf.int vector list
  }

  type auto_group = {
    order : IntInf.int,
    generators : IntMat.t list
  }

  (* ---- Small integer / vector / matrix helpers ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun roundDiv (num : IntInf.int, den : IntInf.int) : IntInf.int =
    let
      val twoNum = IntInf.* (twoI, num)
      val shifted =
        if IntInf.>= (num, zeroI) then IntInf.+ (twoNum, den)
        else IntInf.- (twoNum, den)
      val twoDen = IntInf.* (twoI, den)
    in
      IntInf.quot (shifted, twoDen)
    end

  fun dotVec (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int =
    let
      val n = Vector.length a
      fun go (i, acc) =
        if i >= n then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (a, i), Vector.sub (b, i))))
    in
      go (0, zeroI)
    end

  fun matVecMul (m : IntMat.t, v : IntInf.int vector) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (r, fn i =>
        let
          fun go (j, acc) =
            if j >= c then acc
            else go (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (m, i, j), Vector.sub (v, j))))
        in
          go (0, zeroI)
        end)
    end

  fun evalQuadVec (g : IntMat.t, v : IntInf.int vector) : IntInf.int =
    dotVec (v, matVecMul (g, v))

  fun evalBilinVec (g : IntMat.t, u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
    dotVec (u, matVecMul (g, v))

  fun negVec (v : IntInf.int vector) : IntInf.int vector =
    Vector.map IntInf.~ v

  fun cmpIntVec (a : IntInf.int vector, b : IntInf.int vector) : order =
    let
      val n = Vector.length a
      val m = Vector.length b
    in
      case Int.compare (n, m) of
        EQUAL =>
          let
            fun go i =
              if i >= n then EQUAL
              else
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun invUnimodular (u : IntMat.t) : IntMat.t =
    let
      val n = IntMat.rows u
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        case RatMat.invOpt (RatMat.fromIntMat u) of
          NONE => MathError.raiseError (MathError.Singular, "Lattice.invUnimodular", "matrix is not unimodular")
        | SOME rInv =>
            let
              val (numMat, den) = RatMat.clearDenom rInv
            in
              if den = oneI then numMat
              else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numMat, i, j), den))
            end
    end

  fun checkSymmetricSquare (oper : string, g : IntMat.t) : int =
    let
      val r = IntMat.rows g
      val c = IntMat.cols g
      val () =
        if r <> c then
          MathError.raiseError (MathError.DimensionMismatch, oper, "matrix must be square")
        else ()
      fun checkSym (i, j) =
        if i >= r then ()
        else if j >= r then checkSym (i + 1, i + 2)
        else if IntMat.sub (g, i, j) <> IntMat.sub (g, j, i) then
          MathError.raiseError (MathError.Domain, oper, "gram matrix must be symmetric")
        else checkSym (i, j + 1)
    in
      checkSym (0, 1);
      r
    end

  fun checkDelta (oper : string, delta : Rational.t) : IntInf.int * IntInf.int =
    let
      val q14 = Rational.make (oneI, IntInf.fromInt 4)
    in
      if Rational.<= (delta, q14) orelse Rational.> (delta, Rational.one) then
        MathError.raiseError (MathError.Domain, oper, "delta must satisfy 1/4 < delta <= 1")
      else (Rational.num delta, Rational.den delta)
    end

  (* ---- Functional balanced map (treap / AVL-style binary tree) for vectors ---- *)

  datatype 'a vec_map =
      VMLeaf
    | VMNode of int * IntInf.int vector * 'a * 'a vec_map * 'a vec_map

  fun vmHeight VMLeaf = 0
    | vmHeight (VMNode (h, _, _, _, _)) = h

  fun vmMk (k, v, l, r) =
    VMNode (1 + Int.max (vmHeight l, vmHeight r), k, v, l, r)

  fun vmRotR (VMNode (_, k, v, VMNode (_, lk, lv, ll, lr), r)) =
        vmMk (lk, lv, ll, vmMk (k, v, lr, r))
    | vmRotR t = t

  fun vmRotL (VMNode (_, k, v, l, VMNode (_, rk, rv, rl, rr))) =
        vmMk (rk, rv, vmMk (k, v, l, rl), rr)
    | vmRotL t = t

  fun vmBalance (k, v, l, r) =
    let
      val hl = vmHeight l
      val hr = vmHeight r
    in
      if hl > hr + 1 then
        case l of
          VMNode (_, _, _, ll, lr) =>
            if vmHeight ll >= vmHeight lr then vmRotR (vmMk (k, v, l, r))
            else vmRotR (vmMk (k, v, vmRotL l, r))
        | VMLeaf => vmMk (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          VMNode (_, _, _, rl, rr) =>
            if vmHeight rr >= vmHeight rl then vmRotL (vmMk (k, v, l, r))
            else vmRotL (vmMk (k, v, l, vmRotR r))
        | VMLeaf => vmMk (k, v, l, r)
      else vmMk (k, v, l, r)
    end

  fun vmLookup (VMLeaf, _) = NONE
    | vmLookup (VMNode (_, k, v, l, r), key) =
        case cmpIntVec (key, k) of
          EQUAL => SOME v
        | LESS => vmLookup (l, key)
        | GREATER => vmLookup (r, key)

  fun vmInsert (VMLeaf, key, value) = VMNode (1, key, value, VMLeaf, VMLeaf)
    | vmInsert (VMNode (_, k, v, l, r), key, value) =
        case cmpIntVec (key, k) of
          EQUAL => vmMk (k, value, l, r)
        | LESS => vmBalance (k, v, vmInsert (l, key, value), r)
        | GREATER => vmBalance (k, v, l, vmInsert (r, key, value))

  (* ---- Exact integer Gram LLL (delegated to ArithFn.lllGramCore) ---- *)

  fun lllGramCoreMat (oper : string, delta : Rational.t, gram : IntMat.t)
      : {u : IntMat.t, zeroCount : int} =
    let
      val _ = checkDelta (oper, delta)
      val n = checkSymmetricSquare (oper, gram)
    in
      if n = 0 then
        {u = IntMat.zero (0, 0), zeroCount = 0}
      else
        let
          val rowsV = IntMat.toRows gram
          val gramArr = Array.tabulate (n, fn i =>
            let val row = Vector.sub (rowsV, i) in
              Array.tabulate (n, fn j => Vector.sub (row, j))
            end)
          val {u = uArr, zeroCount, ...} =
            ArithFn.lllGramCore {delta = delta} gramArr
            handle MathError.Error {kind, msg, ...} =>
              MathError.raiseError (kind, oper, msg)
          val uMat = IntMat.fromRows (Vector.tabulate (n, fn i =>
            Array.vector (Array.sub (uArr, i))))
        in
          {u = uMat, zeroCount = zeroCount}
        end
    end

  fun lllGramInternal (oper : string, delta : Rational.t, gram : IntMat.t)
      : {u : IntMat.t, zeroCount : int, redGram : IntMat.t} =
    let
      val {u, zeroCount} = lllGramCoreMat (oper, delta, gram)
      val redGram =
        if IntMat.rows gram = 0 then IntMat.zero (0, 0)
        else IntMat.mul (IntMat.transpose u, IntMat.mul (gram, u))
    in
      {u = u, zeroCount = zeroCount, redGram = redGram}
    end

  fun lll {delta : Rational.t, removeDeps : bool} (basisCols : IntMat.t) : IntMat.t =
    let
      val _ = checkDelta ("Lattice.lll", delta)
      val m = IntMat.rows basisCols
      val n = IntMat.cols basisCols
    in
      if n = 0 then IntMat.zero (0, 0)
      else if m = 0 then
        if removeDeps then IntMat.zero (n, 0) else IntMat.identity n
      else
        let
          val gram = IntMat.mul (IntMat.transpose basisCols, basisCols)
          val {u, zeroCount} = lllGramCoreMat ("Lattice.lll", delta, gram)
        in
          if not removeDeps then u
          else if zeroCount >= n then IntMat.zero (n, 0)
          else
            IntMat.fromCols (Vector.tabulate (n - zeroCount, fn j =>
              Vector.tabulate (n, fn i => IntMat.sub (u, i, zeroCount + j))))
        end
    end

  fun lllGram {delta : Rational.t} (gram : IntMat.t) : IntMat.t =
    #u (lllGramCoreMat ("Lattice.lllGram", delta, gram))

  fun lllBall (prec : int) {delta : Rational.t} (basisCols : BallLinAlg.real_mat) : IntMat.t =
    let
      val _ = checkDelta ("Lattice.lllBall", delta)
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "Lattice.lllBall", "prec must be positive")
        else ()
      val m = BallLinAlg.realRows basisCols
      val n = BallLinAlg.realCols basisCols
      fun checkFinite () =
        let
          fun loop (i, j, maxPosOpt : IntInf.int option) =
            if i >= m then maxPosOpt
            else if j >= n then loop (i + 1, 0, maxPosOpt)
            else
              let
                val b = BallLinAlg.realSub (basisCols, i, j)
              in
                if not (RealBall.isFinite b) then
                  MathError.raiseError (MathError.Precision, "Lattice.lllBall", "non-finite ball entry")
                else
                  let
                    val mid = RealBall.mid b
                    val nextMax =
                      case BigFloat.toManExp mid of
                        NONE => maxPosOpt
                      | SOME {man, exp} =>
                          let
                            val top = IntInf.+ (exp, IntInf.fromInt (BigFloat.bitLength (BigFloat.fromIntInf man)))
                          in
                            case maxPosOpt of
                              NONE => SOME top
                            | SOME cur => if IntInf.> (top, cur) then SOME top else SOME cur
                          end
                  in
                    loop (i, j + 1, nextMax)
                  end
              end
        in
          loop (0, 0, NONE)
        end
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        case checkFinite () of
          NONE => IntMat.identity n
        | SOME maxTop =>
            let
              val shift = IntInf.- (IntInf.fromInt (Int.max (prec, 64)), maxTop)
              val intMat = IntMat.tabulate (m, n, fn (i, j) =>
                let
                  val mid = RealBall.mid (BallLinAlg.realSub (basisCols, i, j))
                in
                  BigFloat.roundInt (BigFloat.mul2Exp (mid, shift))
                end)
            in
              lll {delta = delta, removeDeps = false} intMat
            end
    end

  (* ---- Integer and algebraic relation detection ---- *)

  fun normalizeSignAndContent (v : IntInf.int vector) : IntInf.int vector =
    let
      val n = Vector.length v
      fun gLoop (i, acc) =
        if i >= n then acc
        else gLoop (i + 1, gcdInf (acc, Vector.sub (v, i)))
      val g = gLoop (0, zeroI)
      val g' = if g = zeroI then oneI else g
      fun firstSign i =
        if i >= n then 1
        else
          let val x = Vector.sub (v, i) in
            if x = zeroI then firstSign (i + 1)
            else if IntInf.< (x, zeroI) then ~1 else 1
          end
      val s = firstSign 0
    in
      Vector.tabulate (n, fn i =>
        let val q = IntInf.quot (Vector.sub (v, i), g') in
          if s < 0 then IntInf.~ q else q
        end)
    end

  fun linDep (prec : int) {bitDrop : int option} (xs : ComplexBall.t vector) : IntInf.int vector =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "Lattice.linDep", "prec must be positive")
        else ()
      val n = Vector.length xs
    in
      if n = 0 then
        MathError.raiseError (MathError.Domain, "Lattice.linDep", "empty input vector")
      else if n = 1 then
        let
          val () =
            if not (ComplexBall.isFinite (Vector.sub (xs, 0))) then
              MathError.raiseError (MathError.Precision, "Lattice.linDep", "non-finite complex ball")
            else ()
        in
          Vector.fromList [oneI]
        end
      else
        let
          fun scan (i, maxTopOpt : IntInf.int option, minRadAccOpt : IntInf.int option, hasImag : bool) =
            if i >= n then (maxTopOpt, minRadAccOpt, hasImag)
            else
              let
                val z = Vector.sub (xs, i)
                val () =
                  if not (ComplexBall.isFinite z) then
                    MathError.raiseError (MathError.Precision, "Lattice.linDep", "non-finite complex ball")
                  else ()
                val re = ComplexBall.re z
                val im = ComplexBall.im z
                fun updTop (b, curOpt) =
                  case BigFloat.toManExp (RealBall.mid b) of
                    NONE => curOpt
                  | SOME {man, exp} =>
                      let val top = IntInf.+ (exp, IntInf.fromInt (BigFloat.bitLength (BigFloat.fromIntInf man))) in
                        case curOpt of
                          NONE => SOME top
                        | SOME cur => if IntInf.> (top, cur) then SOME top else SOME cur
                      end
                fun updAcc (b, curOpt) =
                  case RealBall.absAccuracyBits b of
                    NONE => curOpt
                  | SOME bits =>
                      let val bInf = IntInf.fromInt bits in
                        case curOpt of
                          NONE => SOME bInf
                        | SOME cur => if IntInf.< (bInf, cur) then SOME bInf else SOME cur
                      end
                val t1 = updTop (re, maxTopOpt)
                val t2 = updTop (im, t1)
                val a1 = updAcc (re, minRadAccOpt)
                val a2 = updAcc (im, a1)
                val hi = hasImag orelse not (RealBall.isZero im)
              in
                scan (i + 1, t2, a2, hi)
              end
          val (maxTopOpt, minRadAccOpt, hasImag) = scan (0, NONE, NONE, false)
        in
          case maxTopOpt of
            NONE => Vector.tabulate (n, fn i => if i = 0 then oneI else zeroI)
          | SOME maxTop =>
              let
                val availBits =
                  case minRadAccOpt of
                    NONE => prec
                  | SOME minAbsAcc =>
                      let
                        val relBits = IntInf.+ (maxTop, minAbsAcc)
                      in
                        if IntInf.<= (relBits, IntInf.fromInt 16) then 16
                        else if IntInf.>= (relBits, IntInf.fromInt prec) then prec
                        else IntInf.toInt relBits
                      end
                val drop =
                  case bitDrop of
                    SOME d => Int.max (0, d)
                  | NONE => Int.max (4, availBits div 10)
                val effBits = Int.max (16, availBits - drop)
                val shift = IntInf.- (IntInf.fromInt effBits, maxTop)
                val extraRows = if hasImag then 2 else 1
                val rows = n + extraRows
                val mat = IntMat.tabulate (rows, n, fn (i, j) =>
                  if i < n then
                    if i = j then oneI else zeroI
                  else if i = n then
                    BigFloat.roundInt (BigFloat.mul2Exp (RealBall.mid (ComplexBall.re (Vector.sub (xs, j))), shift))
                  else
                    BigFloat.roundInt (BigFloat.mul2Exp (RealBall.mid (ComplexBall.im (Vector.sub (xs, j))), shift)))
                val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
                val u = lll {delta = delta, removeDeps = false} mat
                (* Pick the shortest relation across all reduced columns *)
                fun colVec j = Vector.tabulate (n, fn i => IntMat.sub (u, i, j))
                val matU = IntMat.mul (mat, u)
                fun colNormSq j =
                  let
                    fun go (i, acc) =
                      if i >= rows then acc
                      else
                        let val x = IntMat.sub (matU, i, j) in
                          go (i + 1, IntInf.+ (acc, IntInf.* (x, x)))
                        end
                  in
                    go (0, zeroI)
                  end
                fun bestCol (j, bIdx, bNorm) =
                  if j >= n then bIdx
                  else
                    let val nj = colNormSq j in
                      if IntInf.< (nj, bNorm) then bestCol (j + 1, j, nj)
                      else bestCol (j + 1, bIdx, bNorm)
                    end
                val chosen = bestCol (1, 0, colNormSq 0)
              in
                normalizeSignAndContent (colVec chosen)
              end
        end
    end

  (* Evaluate IntPoly at ComplexBall *)
  fun evalPolyBall (prec : int, p : IntPoly.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val d = IntPoly.degree p
      fun go (k, acc) =
        if k < 0 then acc
        else
          let
            val ck = ComplexBall.fromIntInf (IntPoly.coeff (p, k))
          in
            go (k - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z), ck))
          end
    in
      if d < 0 then ComplexBall.zero
      else go (d, ComplexBall.zero)
    end

  (* Small Berlekamp-Zassenhaus squarefree integer polynomial factoring for algDep *)
  fun factorSquareFreeIntPoly (p : IntPoly.t) : IntPoly.t list =
    let
      val p0 = IntPoly.primitivePart p
      val d = IntPoly.degree p0
    in
      if d <= 1 then [p0]
      else
        let
          val lc = IntPoly.lead p0
          fun findPrime (q : IntInf.int) =
            if IntInf.rem (lc, q) = zeroI then findPrime (Prime.nextPrime (IntInf.+ (q, oneI)))
            else
              let
                val (_, modFacs) = PolyCtx.factorModPrime (q, p0)
                val isSqf = List.all (fn (_, e) => e = 1) modFacs
              in
                if isSqf then (q, List.map #1 modFacs)
                else findPrime (Prime.nextPrime (IntInf.+ (q, oneI)))
              end
          val (q, modFacs) = findPrime (IntInf.fromInt 3)
        in
          if List.length modFacs <= 1 then [p0]
          else
            let
              val coeffs = IntPoly.toCoeffs p0
              val normInf = Vector.foldl (fn (c, acc) =>
                let val a = IntInf.abs c in if IntInf.> (a, acc) then a else acc end) zeroI coeffs
              (* Landau-Mignotte bound for coefficients of factors of lc * p0 *)
              val bound = IntInf.* (IntInf.* (IntInf.fromInt (d + 1), IntInf.pow (twoI, d)),
                                    IntInf.* (normInf, IntInf.abs lc))
              val target = IntInf.* (twoI, bound)
              fun findLiftExp (k, pw) =
                if IntInf.> (pw, target) then (k, pw)
                else findLiftExp (k + 1, IntInf.* (pw, q))
              val (liftExp, modM) = findLiftExp (1, q)
              val halfM = IntInf.quot (modM, twoI)
              val lifted = IntPoly.henselLift {poly = p0, factors = modFacs, prime = q, liftExp = liftExp}
              val facVec = Vector.fromList lifted
              val numFacs = Vector.length facVec

              fun symResidue x =
                let val r = IntInf.mod (x, modM) in
                  if IntInf.> (r, halfM) then IntInf.- (r, modM) else r
                end

              fun polyMulMod (a : IntPoly.t, b : IntPoly.t) : IntPoly.t =
                let
                  val ab = IntPoly.mul (a, b)
                  val cs = IntPoly.toCoeffs ab
                in
                  IntPoly.fromCoeffs (Vector.map symResidue cs)
                end

              fun trySubset (remPoly : IntPoly.t, remIdxs : int list, size : int) : IntPoly.t list =
                if IntPoly.degree remPoly <= 0 then []
                else if size * 2 > List.length remIdxs then [IntPoly.primitivePart remPoly]
                else
                  let
                    val remLead = IntPoly.lead remPoly
                    fun choose (0, _, chosen) =
                          let
                            val prodMod = List.foldl (fn (idx, acc) =>
                              polyMulMod (acc, Vector.sub (facVec, idx))) IntPoly.one chosen
                            val candScaled = IntPoly.fromCoeffs (Vector.map (fn c =>
                              symResidue (IntInf.* (remLead, c))) (IntPoly.toCoeffs prodMod))
                            val cand = IntPoly.primitivePart candScaled
                          in
                            if IntPoly.degree cand >= 1 andalso IntPoly.degree cand < IntPoly.degree remPoly then
                              case IntPoly.exactDiv (remPoly, cand) of
                                SOME quo => SOME (cand, quo, chosen)
                              | NONE => NONE
                            else NONE
                          end
                      | choose (_, [], _) = NONE
                      | choose (k, i :: rest, chosen) =
                          case choose (k - 1, rest, i :: chosen) of
                            SOME res => SOME res
                          | NONE => choose (k, rest, chosen)
                  in
                    case choose (size, remIdxs, []) of
                      SOME (fac, quo, used) =>
                        let
                          val restIdxs = List.filter (fn x => not (List.exists (fn y => y = x) used)) remIdxs
                        in
                          fac :: trySubset (quo, restIdxs, size)
                        end
                    | NONE => trySubset (remPoly, remIdxs, size + 1)
                  end
              val allIdxs = List.tabulate (numFacs, fn i => i)
            in
              trySubset (p0, allIdxs, 1)
            end
        end
    end

  fun factorIntPolyIrr (p : IntPoly.t) : IntPoly.t list =
    let
      fun sqfDecomp (q : IntPoly.t, acc : IntPoly.t list) : IntPoly.t list =
        if IntPoly.degree q <= 0 then acc
        else
          let
            val qp = IntPoly.primitivePart q
            val g = IntPoly.gcd (qp, IntPoly.deriv qp)
          in
            if IntPoly.degree g <= 0 then
              factorSquareFreeIntPoly qp @ acc
            else
              let
                val sqfPart =
                  case IntPoly.exactDiv (qp, g) of
                    SOME f => f
                  | NONE => qp
                val acc' = factorSquareFreeIntPoly sqfPart @ acc
              in
                sqfDecomp (g, acc')
              end
          end
    in
      sqfDecomp (p, [])
    end

  fun algDep (prec : int) {degree : int, bitDrop : int option} (z : ComplexBall.t) : IntPoly.t =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "Lattice.algDep", "prec must be positive")
        else if degree < 1 then
          MathError.raiseError (MathError.Domain, "Lattice.algDep", "degree must be at least 1")
        else if not (ComplexBall.isFinite z) then
          MathError.raiseError (MathError.Precision, "Lattice.algDep", "non-finite complex ball")
        else ()
      val wp = Int.max (prec + 32, 64)
      val pows = Array.array (degree + 1, ComplexBall.one)
      fun fillPow k =
        if k > degree then ()
        else (Array.update (pows, k, ComplexBall.mul wp (Array.sub (pows, k - 1), z)); fillPow (k + 1))
      val () = fillPow 1
      val rel = linDep prec {bitDrop = bitDrop} (Array.vector pows)
      val rawPoly = IntPoly.primitivePart (IntPoly.fromCoeffs rel)
      (* Strip trivial x factors unless z contains 0 *)
      fun stripX p =
        if IntPoly.degree p > 1 andalso IntPoly.coeff (p, 0) = zeroI andalso not (ComplexBall.containsZero z) then
          case IntPoly.exactDiv (p, IntPoly.x) of
            SOME q => stripX (IntPoly.primitivePart q)
          | NONE => p
        else p
      val cleanPoly = stripX rawPoly
      val factors = factorIntPolyIrr cleanPoly
    in
      case factors of
        [] => cleanPoly
      | [f] => IntPoly.primitivePart f
      | f0 :: rest =>
          let
            fun score f = RealBall.mid (ComplexBall.abs wp (evalPolyBall (wp, f, z)))
            fun pickBest ([], bestF, _) = IntPoly.primitivePart bestF
              | pickBest (f :: tl, bestF, bestS) =
                  let
                    val s = score f
                    val ord = BigFloat.compare (s, bestS)
                  in
                    if ord = LESS orelse (ord = EQUAL andalso IntPoly.degree f < IntPoly.degree bestF) then
                      pickBest (tl, f, s)
                    else pickBest (tl, bestF, bestS)
                  end
          in
            pickBest (rest, f0, score f0)
          end
    end

  (* ---- Exact rational LDL^T verification + high-precision Fincke-Pohst ---- *)

  fun gramWorkPrec (g : IntMat.t) : int =
    let
      val r = IntMat.rows g
      val c = IntMat.cols g
      fun loop (i, j, mx) =
        if i >= r then mx
        else if j >= c then loop (i + 1, 0, mx)
        else
          let val bl = MathBits.bitLength (IntInf.abs (IntMat.sub (g, i, j))) in
            loop (i, j + 1, if bl > mx then bl else mx)
          end
      val maxBits = loop (0, 0, 0)
    in
      Int.max (128, 2 * maxBits + 64)
    end

  fun exactCholeskyRat (oper : string, g : IntMat.t)
      : {dRat : Rational.t array, qRat : Rational.t array array} =
    let
      val n = checkSymmetricSquare (oper, g)
      val dRat = Array.array (n, Rational.zero)
      val qRat = Array.tabulate (n, fn _ => Array.array (n, Rational.zero))
      fun step i =
        if i >= n then ()
        else
          let
            fun compJ j =
              if j > i then ()
              else
                let
                  fun sumK (k, acc) =
                    if k >= j then acc
                    else
                      let
                        val dk = Array.sub (dRat, k)
                        val qki = Array.sub (Array.sub (qRat, k), i)
                        val qkj = Array.sub (Array.sub (qRat, k), j)
                      in
                        sumK (k + 1, Rational.+ (acc, Rational.* (dk, Rational.* (qki, qkj))))
                      end
                  val gij = Rational.fromIntInf (IntMat.sub (g, i, j))
                  val diff = Rational.- (gij, sumK (0, Rational.zero))
                in
                  if i = j then
                    if Rational.<= (diff, Rational.zero) then
                      MathError.raiseError (MathError.Domain, oper, "gram matrix is not positive definite")
                    else Array.update (dRat, i, diff)
                  else
                    Array.update (Array.sub (qRat, j), i, Rational./ (diff, Array.sub (dRat, j)));
                  compJ (j + 1)
                end
          in
            Array.update (Array.sub (qRat, i), i, Rational.one);
            compJ 0;
            step (i + 1)
          end
      val () = step 0
    in
      {dRat = dRat, qRat = qRat}
    end

  fun exactCholeskyLDL (oper : string, wp : int, g : IntMat.t)
      : {dRat : Rational.t array, qRat : Rational.t array array,
         dBall : RealBall.t array, qBall : RealBall.t array array} =
    let
      val {dRat, qRat} = exactCholeskyRat (oper, g)
      val n = Array.length dRat
      val dBall = Array.tabulate (n, fn i => RealBall.fromRational wp (Array.sub (dRat, i)))
      val qBall = Array.tabulate (n, fn i =>
        Array.tabulate (n, fn j => RealBall.fromRational wp (Array.sub (Array.sub (qRat, i), j))))
    in
      {dRat = dRat, qRat = qRat, dBall = dBall, qBall = qBall}
    end

  fun boundInterval (wp : int, sk : RealBall.t, dk : RealBall.t, rem : RealBall.t) : IntInf.int * IntInf.int =
    let
      val remHi = RealBall.upper wp rem
      val dkLo = RealBall.lower wp dk
      val () =
        if BigFloat.le (dkLo, BigFloat.zero) then
          MathError.raiseError (MathError.Precision, "Lattice.boundInterval", "insufficient Cholesky working precision")
        else ()
      val radHi =
        if BigFloat.le (remHi, BigFloat.zero) then BigFloat.zero
        else BigFloat.sqrt (wp, BigFloat.ToPosInf, BigFloat.divide (wp, BigFloat.ToPosInf, remHi, dkLo))
      val negSkLo = BigFloat.neg (RealBall.upper wp sk)
      val negSkHi = BigFloat.neg (RealBall.lower wp sk)
      val lo = BigFloat.ceil (BigFloat.sub (wp, BigFloat.ToNegInf, negSkLo, radHi))
      val hi = BigFloat.floor (BigFloat.add (wp, BigFloat.ToPosInf, negSkHi, radHi))
    in
      (lo, hi)
    end

  (* Lazy Schnorr-Euchner zigzag over [lo, hi] starting near center.
     `tryVal v` returns true when v is within the current bound, false if pruned. *)
  fun appSchnorrPruned (center : IntInf.int, lo : IntInf.int, hi : IntInf.int,
                        wp : int, sk : RealBall.t, tryVal : IntInf.int -> bool) : unit =
    if IntInf.> (lo, hi) then ()
    else
      let
        val start =
          if IntInf.< (center, lo) then lo
          else if IntInf.> (center, hi) then hi
          else center
        fun go (step : IntInf.int, upAlive : bool, dnAlive : bool) : unit =
          if not upAlive andalso not dnAlive then ()
          else
            let
              val up = IntInf.+ (start, step)
              val dn = IntInf.- (start, step)
              val upOk = upAlive andalso IntInf.<= (up, hi)
              val dnOk = dnAlive andalso step <> zeroI andalso IntInf.>= (dn, lo)
              val upNext =
                if not upOk then false
                else if tryVal up then true
                else not (RealBall.isNonNegative (RealBall.add wp (RealBall.fromIntInf up, sk)))
              val dnNext =
                if step = zeroI then dnAlive andalso IntInf.> (start, lo)
                else if not dnOk then false
                else if tryVal dn then true
                else not (RealBall.isNonPositive (RealBall.add wp (RealBall.fromIntInf dn, sk)))
            in
              if not upNext andalso not dnNext then ()
              else go (IntInf.+ (step, oneI), upNext, dnNext)
            end
      in
        go (zeroI, true, true)
      end

  fun qfMinim {gram : IntMat.t, boundOpt : IntInf.int option, maxVecsOpt : int option} : minim_result =
    let
      val n = checkSymmetricSquare ("Lattice.qfMinim", gram)
      val maxVecs =
        case maxVecsOpt of
          NONE => ~1
        | SOME m => if m < 0 then 0 else m
      val _ = exactCholeskyRat ("Lattice.qfMinim", gram)
    in
      if n = 0 then
        {count = zeroI, maxNorm = Rational.zero, vectors = []}
      else
        case boundOpt of
          SOME b =>
            if IntInf.<= (b, zeroI) then
              {count = zeroI, maxNorm = Rational.zero, vectors = []}
            else
              let
                val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
                val {u = lllU, redGram = gRed, ...} = lllGramInternal ("Lattice.qfMinim", delta, gram)
                val wp = Int.max (gramWorkPrec gRed, 2 * MathBits.bitLength b + 64)
                val {dBall, qBall, ...} = exactCholeskyLDL ("Lattice.qfMinim", wp, gRed)
                val xArr = Array.array (n, zeroI)
                val count = ref zeroI
                val maxFound = ref zeroI
                val vecs : IntInf.int vector list ref = ref []
                val vecCount = ref 0
                val bBall = RealBall.fromIntInf b

                fun search (k : int, remBudget : RealBall.t, allZero : bool) : unit =
                  if k < 0 then
                    if allZero then ()
                    else
                      let
                        val xVec = Array.vector xArr
                        val norm = evalQuadVec (gRed, xVec)
                      in
                        if IntInf.> (norm, zeroI) andalso IntInf.<= (norm, b) then
                          (count := IntInf.+ (!count, twoI);
                           if IntInf.> (norm, !maxFound) then maxFound := norm else ();
                           if maxVecs < 0 orelse !vecCount < maxVecs then
                             (vecs := matVecMul (lllU, xVec) :: !vecs;
                              vecCount := !vecCount + 1)
                           else ())
                        else ()
                      end
                  else if RealBall.isNegative remBudget then ()
                  else
                    let
                      val qRow = Array.sub (qBall, k)
                      fun sumQ (j, acc) =
                        if j >= n then acc
                        else
                          let val xj = Array.sub (xArr, j) in
                            if xj = zeroI then sumQ (j + 1, acc)
                            else sumQ (j + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (qRow, j), RealBall.fromIntInf xj)))
                          end
                      val sk = sumQ (k + 1, RealBall.zero)
                      val dk = Array.sub (dBall, k)
                      val (lo, hi) = boundInterval (wp, sk, dk, remBudget)
                      fun tryVal xk =
                        let
                          val () = Array.update (xArr, k, xk)
                          val term = RealBall.mul wp (dk, RealBall.sqr wp (RealBall.add wp (RealBall.fromIntInf xk, sk)))
                          val nextRem = RealBall.sub wp (remBudget, term)
                        in
                          search (k - 1, nextRem, allZero andalso xk = zeroI)
                        end
                    in
                      if allZero then
                        let
                          fun loopPos v =
                            if IntInf.> (v, hi) then ()
                            else (tryVal v; loopPos (IntInf.+ (v, oneI)))
                        in
                          if IntInf.<= (lo, zeroI) andalso IntInf.<= (zeroI, hi) then tryVal zeroI else ();
                          loopPos oneI
                        end
                      else
                        let
                          fun loopRng v =
                            if IntInf.> (v, hi) then ()
                            else (tryVal v; loopRng (IntInf.+ (v, oneI)))
                        in
                          loopRng lo
                        end
                    end
              in
                search (n - 1, bBall, true);
                {count = !count, maxNorm = Rational.fromIntInf (!maxFound), vectors = List.rev (!vecs)}
              end
        | NONE =>
            let
              val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
              val {u = lllU, redGram = gRed, ...} = lllGramInternal ("Lattice.qfMinim", delta, gram)
              val wp = gramWorkPrec gRed
              val {dBall, qBall, ...} = exactCholeskyLDL ("Lattice.qfMinim", wp, gRed)
              fun minDiag (i, cur) =
                if i >= n then cur
                else
                  let val d = IntMat.sub (gRed, i, i) in
                    if IntInf.< (d, cur) then minDiag (i + 1, d) else minDiag (i + 1, cur)
                  end
              val bestNorm = ref (minDiag (1, IntMat.sub (gRed, 0, 0)))
              val xArr = Array.array (n, zeroI)
              val count = ref zeroI
              val vecs : IntInf.int vector list ref = ref []
              val vecCount = ref 0

              fun search (k : int, usedNorm : RealBall.t, allZero : bool) : unit =
                let
                  val curB = RealBall.fromIntInf (!bestNorm)
                  val remBudget = RealBall.sub wp (curB, usedNorm)
                in
                  if k < 0 then
                    if allZero then ()
                    else
                      let
                        val xVec = Array.vector xArr
                        val norm = evalQuadVec (gRed, xVec)
                      in
                        if IntInf.> (norm, zeroI) andalso IntInf.<= (norm, !bestNorm) then
                          if IntInf.< (norm, !bestNorm) then
                            (bestNorm := norm;
                             count := twoI;
                             if maxVecs = 0 then (vecs := []; vecCount := 0)
                             else (vecs := [matVecMul (lllU, xVec)]; vecCount := 1))
                          else
                            (count := IntInf.+ (!count, twoI);
                             if maxVecs < 0 orelse !vecCount < maxVecs then
                               (vecs := matVecMul (lllU, xVec) :: !vecs;
                                vecCount := !vecCount + 1)
                             else ())
                        else ()
                      end
                  else if RealBall.isNegative remBudget then ()
                  else
                    let
                      val qRow = Array.sub (qBall, k)
                      fun sumQ (j, acc) =
                        if j >= n then acc
                        else
                          let val xj = Array.sub (xArr, j) in
                            if xj = zeroI then sumQ (j + 1, acc)
                            else sumQ (j + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (qRow, j), RealBall.fromIntInf xj)))
                          end
                      val sk = sumQ (k + 1, RealBall.zero)
                      val dk = Array.sub (dBall, k)
                      val (lo, hi) = boundInterval (wp, sk, dk, remBudget)
                      val center = BigFloat.roundInt (RealBall.mid (RealBall.neg sk))
                      fun tryVal xk =
                        let
                          val curRem = RealBall.sub wp (RealBall.fromIntInf (!bestNorm), usedNorm)
                        in
                          if RealBall.isNegative curRem then false
                          else
                            let
                              val () = Array.update (xArr, k, xk)
                              val term = RealBall.mul wp (dk, RealBall.sqr wp (RealBall.add wp (RealBall.fromIntInf xk, sk)))
                              val nextUsed = RealBall.add wp (usedNorm, term)
                            in
                              if not (RealBall.provablyGt (nextUsed, RealBall.fromIntInf (!bestNorm))) then
                                (search (k - 1, nextUsed, allZero andalso xk = zeroI); true)
                              else false
                            end
                        end
                    in
                      if allZero then
                        (if IntInf.<= (lo, zeroI) andalso IntInf.<= (zeroI, hi) then ignore (tryVal zeroI) else ();
                         appSchnorrPruned (center, oneI, hi, wp, sk, tryVal))
                      else
                        appSchnorrPruned (center, lo, hi, wp, sk, tryVal)
                    end
                end
            in
              search (n - 1, RealBall.zero, true);
              {count = !count, maxNorm = Rational.fromIntInf (!bestNorm), vectors = List.rev (!vecs)}
            end
    end

  (* ---- Lazy Fincke-Pohst stream (`forQfVec`) ---- *)

  datatype fp_frame =
      FPFrame of {
        k : int,
        sk : RealBall.t,
        dk : RealBall.t,
        remBudget : RealBall.t,
        allZero : bool,
        nextVal : IntInf.int,
        hi : IntInf.int,
        zeroPending : bool
      }

  fun forQfVec (gram : IntMat.t, bound : IntInf.int) : IntInf.int vector MathIter.stream =
    let
      val n = checkSymmetricSquare ("Lattice.forQfVec", gram)
      val _ = exactCholeskyRat ("Lattice.forQfVec", gram)
    in
      if n = 0 orelse IntInf.<= (bound, zeroI) then MathIter.Nil
      else
        let
          val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
          val {u = lllU, redGram = gRed, ...} = lllGramInternal ("Lattice.forQfVec", delta, gram)
          val wp = Int.max (gramWorkPrec gRed, 2 * MathBits.bitLength bound + 64)
          val {dBall, qBall, ...} = exactCholeskyLDL ("Lattice.forQfVec", wp, gRed)

          fun makeFrame (k : int, xVec : IntInf.int vector, remBudget : RealBall.t, allZero : bool) : fp_frame option =
            if RealBall.isNegative remBudget then NONE
            else
              let
                val qRow = Array.sub (qBall, k)
                fun sumQ (j, acc) =
                  if j >= n then acc
                  else
                    let val xj = Vector.sub (xVec, j) in
                      if xj = zeroI then sumQ (j + 1, acc)
                      else sumQ (j + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (qRow, j), RealBall.fromIntInf xj)))
                    end
                val sk = sumQ (k + 1, RealBall.zero)
                val dk = Array.sub (dBall, k)
                val (lo, hi) = boundInterval (wp, sk, dk, remBudget)
              in
                if allZero then
                  let
                    val zp = IntInf.<= (lo, zeroI) andalso IntInf.<= (zeroI, hi)
                  in
                    if not zp andalso IntInf.> (oneI, hi) then NONE
                    else SOME (FPFrame {k = k, sk = sk, dk = dk, remBudget = remBudget,
                                        allZero = true, nextVal = oneI, hi = hi, zeroPending = zp})
                  end
                else if IntInf.> (lo, hi) then NONE
                else SOME (FPFrame {k = k, sk = sk, dk = dk, remBudget = remBudget,
                                    allZero = false, nextVal = lo, hi = hi, zeroPending = false})
              end

          fun stepStack (stack : (fp_frame * IntInf.int vector) list) : IntInf.int vector MathIter.stream =
            case stack of
              [] => MathIter.Nil
            | (FPFrame f, xVec) :: rest =>
                let
                  val k = #k f
                  val (valOpt, nextFrameOpt) =
                    if #zeroPending f then
                      (SOME zeroI,
                       if IntInf.<= (#nextVal f, #hi f) then
                         SOME (FPFrame {k = k, sk = #sk f, dk = #dk f, remBudget = #remBudget f,
                                        allZero = #allZero f, nextVal = #nextVal f, hi = #hi f, zeroPending = false})
                       else NONE)
                    else if IntInf.<= (#nextVal f, #hi f) then
                      let val v = #nextVal f
                          val nv = IntInf.+ (v, oneI)
                      in
                        (SOME v,
                         if IntInf.<= (nv, #hi f) then
                           SOME (FPFrame {k = k, sk = #sk f, dk = #dk f, remBudget = #remBudget f,
                                          allZero = #allZero f, nextVal = nv, hi = #hi f, zeroPending = false})
                         else NONE)
                      end
                    else (NONE, NONE)
                  val rest' =
                    case nextFrameOpt of
                      NONE => rest
                    | SOME nf => (nf, xVec) :: rest
                in
                  case valOpt of
                    NONE => stepStack rest'
                  | SOME xk =>
                      let
                        val xVec' = Vector.tabulate (n, fn i => if i = k then xk else Vector.sub (xVec, i))
                        val allZ' = #allZero f andalso xk = zeroI
                      in
                        if k = 0 then
                          if allZ' then stepStack rest'
                          else
                            let val norm = evalQuadVec (gRed, xVec') in
                              if IntInf.> (norm, zeroI) andalso IntInf.<= (norm, bound) then
                                MathIter.Cons (matVecMul (lllU, xVec'), fn () => stepStack rest')
                              else stepStack rest'
                            end
                        else
                          let
                            val term = RealBall.mul wp (#dk f, RealBall.sqr wp (RealBall.add wp (RealBall.fromIntInf xk, #sk f)))
                            val nextRem = RealBall.sub wp (#remBudget f, term)
                          in
                            case makeFrame (k - 1, xVec', nextRem, allZ') of
                              NONE => stepStack rest'
                            | SOME child => stepStack ((child, xVec') :: rest')
                          end
                      end
                end

          val initVec = Vector.tabulate (n, fn _ => zeroI)
          val initFrame = makeFrame (n - 1, initVec, RealBall.fromIntInf bound, true)
        in
          case initFrame of
            NONE => MathIter.Nil
          | SOME fr => stepStack [(fr, initVec)]
        end
    end

  (* ---- Representation counts (`qfRep`) ---- *)

  fun qfRep {gram : IntMat.t, bound : int, oddOnly : bool} : IntInf.int vector =
    let
      val n = checkSymmetricSquare ("Lattice.qfRep", gram)
      val () =
        if bound < 0 then
          MathError.raiseError (MathError.Domain, "Lattice.qfRep", "bound must be non-negative")
        else ()
      val _ = exactCholeskyRat ("Lattice.qfRep", gram)
    in
      if bound = 0 then Vector.fromList []
      else if n = 0 then Vector.tabulate (bound, fn _ => zeroI)
      else
        let
          val counts = Array.array (bound, zeroI)
          val searchBound =
            if oddOnly then IntInf.fromInt bound
            else IntInf.* (twoI, IntInf.fromInt bound)
          val stream = forQfVec (gram, searchBound)
          fun consume s =
            case s of
              MathIter.Nil => ()
            | MathIter.Cons (v, rest) =>
                let
                  val norm = evalQuadVec (gram, v)
                  val idxOpt =
                    if oddOnly then
                      if IntInf.<= (norm, searchBound) andalso IntInf.> (norm, zeroI) then
                        SOME (IntInf.toInt norm - 1)
                      else NONE
                    else
                      if IntInf.rem (norm, twoI) = zeroI andalso IntInf.> (norm, zeroI) then
                        let val k = IntInf.toInt (IntInf.quot (norm, twoI)) in
                          if k >= 1 andalso k <= bound then SOME (k - 1) else NONE
                        end
                      else NONE
                in
                  (case idxOpt of
                     SOME idx => Array.update (counts, idx, IntInf.+ (Array.sub (counts, idx), oneI))
                   | NONE => ());
                  consume (rest ())
                end
        in
          consume stream;
          Array.vector counts
        end
    end

  (* ---- Closest vector problem (`qfCvp`) ---- *)

  fun qfCvp (prec : int) {gram : IntMat.t, target : RealBall.t vector,
                          boundOpt : RealBall.t option, maxVecsOpt : int option} : cvp_result =
    let
      val () =
        if prec < 1 then
          MathError.raiseError (MathError.Domain, "Lattice.qfCvp", "prec must be positive")
        else ()
      val n = checkSymmetricSquare ("Lattice.qfCvp", gram)
      val () =
        if Vector.length target <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Lattice.qfCvp", "target dimension mismatch")
        else ()
      val () =
        if not (Vector.all RealBall.isFinite target) then
          MathError.raiseError (MathError.Precision, "Lattice.qfCvp", "non-finite target entry")
        else ()
      val () =
        case boundOpt of
          SOME bnd =>
            if not (RealBall.isFinite bnd) then
              MathError.raiseError (MathError.Precision, "Lattice.qfCvp", "non-finite distance bound")
            else ()
        | NONE => ()
      val _ = exactCholeskyRat ("Lattice.qfCvp", gram)
      val maxVecs =
        case maxVecsOpt of
          NONE => ~1
        | SOME m => if m < 0 then 0 else m
    in
      if n = 0 then
        case boundOpt of
          SOME bnd =>
            if RealBall.isNegative bnd then
              {count = zeroI, maxDist = RealBall.zero, vectors = []}
            else
              {count = oneI, maxDist = RealBall.zero, vectors = if maxVecs = 0 then [] else [Vector.fromList []]}
        | NONE =>
            {count = oneI, maxDist = RealBall.zero, vectors = if maxVecs = 0 then [] else [Vector.fromList []]}
      else
        let
          val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
          val {u = lllU, redGram = gRed, ...} = lllGramInternal ("Lattice.qfCvp", delta, gram)
          val wp = Int.max (Int.max (prec + 64, 128), gramWorkPrec gRed)
          val lllUInv = invUnimodular lllU
          val targetRed = Vector.tabulate (n, fn i =>
            let
              fun dot (j, acc) =
                if j >= n then acc
                else
                  let val c = IntMat.sub (lllUInv, i, j) in
                    if c = zeroI then dot (j + 1, acc)
                    else dot (j + 1, RealBall.add wp (acc, RealBall.mul wp (RealBall.fromIntInf c, Vector.sub (target, j))))
                  end
            in
              dot (0, RealBall.zero)
            end)
          val {dBall, qBall, ...} = exactCholeskyLDL ("Lattice.qfCvp", wp, gRed)

          fun evalDistRed (yVec : IntInf.int vector) : RealBall.t =
            let
              val diff = Array.tabulate (n, fn i =>
                RealBall.sub wp (RealBall.fromIntInf (Vector.sub (yVec, i)), Vector.sub (targetRed, i)))
              fun outer (i, acc) =
                if i >= n then acc
                else
                  let
                    val di = Array.sub (diff, i)
                    fun inner (j, s) =
                      if j >= n then s
                      else
                        let val gij = IntMat.sub (gRed, i, j) in
                          if gij = zeroI then inner (j + 1, s)
                          else inner (j + 1, RealBall.add wp (s, RealBall.mul wp (RealBall.fromIntInf gij, Array.sub (diff, j))))
                        end
                  in
                    outer (i + 1, RealBall.add wp (acc, RealBall.mul wp (di, inner (0, RealBall.zero))))
                  end
            in
              outer (0, RealBall.zero)
            end

          (* Babai nearest plane point for tight initial bound *)
          val babaiArr = Array.array (n, zeroI)
          fun runBabai k =
            if k < 0 then ()
            else
              let
                val qRow = Array.sub (qBall, k)
                fun sumQ (j, acc) =
                  if j >= n then acc
                  else
                    let
                      val zj = RealBall.sub wp (RealBall.fromIntInf (Array.sub (babaiArr, j)), Vector.sub (targetRed, j))
                    in
                      sumQ (j + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (qRow, j), zj)))
                    end
                val est = RealBall.sub wp (Vector.sub (targetRed, k), sumQ (k + 1, RealBall.zero))
              in
                Array.update (babaiArr, k, BigFloat.roundInt (RealBall.mid est));
                runBabai (k - 1)
              end
          val () = runBabai (n - 1)
          val babaiY = Array.vector babaiArr
          val babaiDist = evalDistRed babaiY

          val yArr = Array.array (n, zeroI)
          val count = ref zeroI
          val vecs : IntInf.int vector list ref = ref []
          val vecCount = ref 0
          val roundBall = fn b => RealBall.add prec (b, RealBall.zero)
        in
          case boundOpt of
            SOME bnd =>
              if RealBall.isNegative bnd then
                {count = zeroI, maxDist = RealBall.zero, vectors = []}
              else
                let
                  val maxDist = ref RealBall.zero
                  val hasAny = ref false
                  fun search (k : int, usedDist : RealBall.t) : unit =
                    let
                      val rem = RealBall.sub wp (bnd, usedDist)
                    in
                      if k < 0 then
                        let
                          val yVec = Array.vector yArr
                          val dist = evalDistRed yVec
                        in
                          if not (RealBall.provablyGt (dist, bnd)) then
                            (count := IntInf.+ (!count, oneI);
                             if not (!hasAny) then (hasAny := true; maxDist := dist)
                             else if RealBall.provablyGt (dist, !maxDist) then maxDist := dist
                             else if RealBall.overlaps (dist, !maxDist) then maxDist := RealBall.union wp (!maxDist, dist)
                             else ();
                             if maxVecs < 0 orelse !vecCount < maxVecs then
                               (vecs := matVecMul (lllU, yVec) :: !vecs;
                                vecCount := !vecCount + 1)
                             else ())
                          else ()
                        end
                      else if RealBall.isNegative rem then ()
                      else
                        let
                          val qRow = Array.sub (qBall, k)
                          fun sumQ (j, acc) =
                            if j >= n then acc
                            else
                              let
                                val zj = RealBall.sub wp (RealBall.fromIntInf (Array.sub (yArr, j)), Vector.sub (targetRed, j))
                              in
                                sumQ (j + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (qRow, j), zj)))
                              end
                          val sk = RealBall.sub wp (sumQ (k + 1, RealBall.zero), Vector.sub (targetRed, k))
                          val dk = Array.sub (dBall, k)
                          val (lo, hi) = boundInterval (wp, sk, dk, rem)
                          val center = BigFloat.roundInt (RealBall.mid (RealBall.neg sk))
                          fun tryVal yk =
                            let
                              val () = Array.update (yArr, k, yk)
                              val term = RealBall.mul wp (dk, RealBall.sqr wp (RealBall.add wp (RealBall.fromIntInf yk, sk)))
                              val nextUsed = RealBall.add wp (usedDist, term)
                            in
                              if not (RealBall.provablyGt (nextUsed, bnd)) then (search (k - 1, nextUsed); true)
                              else false
                            end
                        in
                          appSchnorrPruned (center, lo, hi, wp, sk, tryVal)
                        end
                    end
                in
                  search (n - 1, RealBall.zero);
                  {count = !count, maxDist = roundBall (!maxDist), vectors = List.rev (!vecs)}
                end
          | NONE =>
              let
                val bestDist = ref babaiDist
                val pruneBound = ref babaiDist
                fun search (k : int, usedDist : RealBall.t) : unit =
                  let
                    val rem = RealBall.sub wp (!pruneBound, usedDist)
                  in
                    if k < 0 then
                      let
                        val yVec = Array.vector yArr
                        val dist = evalDistRed yVec
                      in
                        if RealBall.provablyLt (dist, !bestDist) then
                          (bestDist := dist;
                           pruneBound := dist;
                           count := oneI;
                           if maxVecs = 0 then (vecs := []; vecCount := 0)
                           else (vecs := [matVecMul (lllU, yVec)]; vecCount := 1))
                        else if not (RealBall.provablyGt (dist, !pruneBound)) then
                          (if BigFloat.lt (RealBall.upper wp dist, RealBall.upper wp (!pruneBound)) then
                             pruneBound := dist
                           else ();
                           bestDist := RealBall.union wp (!bestDist, dist);
                           count := IntInf.+ (!count, oneI);
                           if maxVecs < 0 orelse !vecCount < maxVecs then
                             (vecs := matVecMul (lllU, yVec) :: !vecs;
                              vecCount := !vecCount + 1)
                           else ())
                        else ()
                      end
                    else if RealBall.isNegative rem then ()
                    else
                      let
                        val qRow = Array.sub (qBall, k)
                        fun sumQ (j, acc) =
                          if j >= n then acc
                          else
                            let
                              val zj = RealBall.sub wp (RealBall.fromIntInf (Array.sub (yArr, j)), Vector.sub (targetRed, j))
                            in
                              sumQ (j + 1, RealBall.add wp (acc, RealBall.mul wp (Array.sub (qRow, j), zj)))
                            end
                        val sk = RealBall.sub wp (sumQ (k + 1, RealBall.zero), Vector.sub (targetRed, k))
                        val dk = Array.sub (dBall, k)
                        val (lo, hi) = boundInterval (wp, sk, dk, rem)
                        val center = BigFloat.roundInt (RealBall.mid (RealBall.neg sk))
                        fun tryVal yk =
                          if RealBall.provablyGt (usedDist, !pruneBound) then false
                          else
                            let
                              val () = Array.update (yArr, k, yk)
                              val term = RealBall.mul wp (dk, RealBall.sqr wp (RealBall.add wp (RealBall.fromIntInf yk, sk)))
                              val nextUsed = RealBall.add wp (usedDist, term)
                            in
                              if not (RealBall.provablyGt (nextUsed, !pruneBound)) then (search (k - 1, nextUsed); true)
                              else false
                            end
                      in
                        appSchnorrPruned (center, lo, hi, wp, sk, tryVal)
                      end
                  end
              in
                search (n - 1, RealBall.zero);
                {count = !count, maxDist = roundBall (!bestDist), vectors = List.rev (!vecs)}
              end
        end
    end

  (* ---- Plesken-Souvignier (`qfAuto`, `qfAutoExport`, `qfIsomInit`, `qfIsom`, `qfOrbits`) ---- *)

  fun cmpFpKey (((n1, p1), c1) : fp_key, ((n2, p2), c2) : fp_key) : order =
    case IntInf.compare (n1, n2) of
      EQUAL => (case IntInf.compare (p1, p2) of EQUAL => Int.compare (c1, c2) | ord => ord)
    | ord => ord

  fun cmpFpList ([] : fp_key list, [] : fp_key list) : order = EQUAL
    | cmpFpList ([], _ :: _) = LESS
    | cmpFpList (_ :: _, []) = GREATER
    | cmpFpList (a :: al, b :: bl) =
        case cmpFpKey (a, b) of
          EQUAL => cmpFpList (al, bl)
        | ord => ord

  fun sortFpPairs (xs : (IntInf.int * IntInf.int) list) : (IntInf.int * IntInf.int) list =
    let
      fun cmp ((n1, p1), (n2, p2)) =
        case IntInf.compare (n1, n2) of
          EQUAL => IntInf.compare (p1, p2)
        | ord => ord
      fun merge ([], bs) = bs
        | merge (xs', []) = xs'
        | merge (x :: xr, y :: yr) =
            if cmp (x, y) <> GREATER then x :: merge (xr, y :: yr)
            else y :: merge (x :: xr, yr)
      fun msort [] = []
        | msort [x] = [x]
        | msort lst =
            let
              val len = List.length lst
              val left = List.take (lst, len div 2)
              val right = List.drop (lst, len div 2)
            in
              merge (msort left, msort right)
            end
    in
      msort xs
    end

  fun buildHistogram (sorted : (IntInf.int * IntInf.int) list) : fp_key list =
    case sorted of
      [] => []
    | x :: xs =>
        let
          fun go ([], cur, cnt, acc) = List.rev ((cur, cnt) :: acc)
            | go (y :: ys, cur, cnt, acc) =
                if y = cur then go (ys, cur, cnt + 1, acc)
                else go (ys, y, 1, (cur, cnt) :: acc)
        in
          go (xs, x, 1, [])
        end

  fun sortIntInfs (xs : IntInf.int list) : IntInf.int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if IntInf.<= (x, y) then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun collectSpanningVecs (gRed : IntMat.t, maxNormOpt : IntInf.int option) : IntInf.int vector list * IntInf.int =
    let
      val n = IntMat.rows gRed
      val diags = sortIntInfs (List.tabulate (n, fn i => IntMat.sub (gRed, i, i)))
      fun enumUpTo bound =
        let
          val {vectors, ...} = qfMinim {gram = gRed, boundOpt = SOME bound, maxVecsOpt = NONE}
          val allVecs = List.foldr (fn (v, acc) => v :: negVec v :: acc) [] vectors
        in
          allVecs
        end
      fun hasFullRank (vecs : IntInf.int vector list) : bool =
        if List.length vecs < n then false
        else IntMat.rank (IntMat.fromCols (Vector.fromList vecs)) = n
    in
      case maxNormOpt of
        SOME b => (enumUpTo b, b)
      | NONE =>
          let
            val {vectors = minHalf, maxNorm = minNormQ, ...} =
              qfMinim {gram = gRed, boundOpt = NONE, maxVecsOpt = NONE}
            val minB = Rational.num minNormQ
            val minAll = List.foldr (fn (v, acc) => v :: negVec v :: acc) [] minHalf
          in
            if hasFullRank minAll then (minAll, minB)
            else
              let
                fun tryBounds [] =
                      let val bMax = List.last diags in (enumUpTo bMax, bMax) end
                  | tryBounds (b :: bs) =
                      if IntInf.<= (b, minB) then tryBounds bs
                      else
                        let val vs = enumUpTo b in
                          if hasFullRank vs then (vs, b) else tryBounds bs
                        end
              in
                tryBounds diags
              end
          end
    end

  fun pickBase (n : int, vecArr : IntInf.int vector array, vecMap : int vec_map, gRed : IntMat.t)
      : int array * IntMat.t * IntInf.int =
    let
      (* Check if standard basis e_0..e_{n-1} are all present *)
      fun stdIndices i =
        if i >= n then SOME []
        else
          let
            val ei = Vector.tabulate (n, fn j => if j = i then oneI else zeroI)
          in
            case vmLookup (vecMap, ei) of
              NONE => NONE
            | SOME idx =>
                case stdIndices (i + 1) of
                  NONE => NONE
                | SOME rest => SOME (idx :: rest)
          end
    in
      case stdIndices 0 of
        SOME idxs => (Array.fromList idxs, IntMat.identity n, oneI)
      | NONE =>
          let
            (* Sort indices by norm ascending, greedy rank selection *)
            val numV = Array.length vecArr
            val pairs = List.tabulate (numV, fn i => (i, evalQuadVec (gRed, Array.sub (vecArr, i))))
            fun ins ((i, ni), []) = [(i, ni)]
              | ins ((i, ni), (j, nj) :: rest) =
                  if IntInf.<= (ni, nj) then (i, ni) :: (j, nj) :: rest
                  else (j, nj) :: ins ((i, ni), rest)
            val sorted = List.foldl ins [] pairs
            fun greedy ([], chosen) = List.rev chosen
              | greedy ((idx, _) :: rest, chosen) =
                  if List.length chosen = n then List.rev chosen
                  else
                    let
                      val cols = Vector.fromList (List.map (fn k => Array.sub (vecArr, k)) (chosen @ [idx]))
                      val r = IntMat.rank (IntMat.fromCols cols)
                    in
                      if r > List.length chosen then greedy (rest, idx :: chosen)
                      else greedy (rest, chosen)
                    end
            val chosen = greedy (sorted, [])
            val bMat = IntMat.fromCols (Vector.fromList (List.map (fn k => Array.sub (vecArr, k)) chosen))
            val detB = IntMat.det bMat
            val adjB = IntMat.adjoint bMat
          in
            (Array.fromList chosen, adjB, detB)
          end
    end

  fun qfAuto (gram : IntMat.t, extraGrams : IntMat.t list) : auto_group =
    let
      val n = checkSymmetricSquare ("Lattice.qfAuto", gram)
      val () = List.app (fn eg =>
        if IntMat.rows eg <> n orelse IntMat.cols eg <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Lattice.qfAuto", "extraGram dimension mismatch")
        else ()) extraGrams
      val _ = exactCholeskyRat ("Lattice.qfAuto", gram)
    in
      if n = 0 then {order = oneI, generators = []}
      else if n = 1 then
        {order = twoI, generators = [IntMat.fromRows (Vector.fromList [Vector.fromList [negOneI]])]}
      else
        let
          val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
          val {u = lllU, redGram = gRed, ...} = lllGramInternal ("Lattice.qfAuto", delta, gram)
          val lllUInv = invUnimodular lllU
          val lllUT = IntMat.transpose lllU
          val extraRed = List.map (fn eg => IntMat.mul (lllUT, IntMat.mul (eg, lllU))) extraGrams

          val (allVecs, _) = collectSpanningVecs (gRed, NONE)
          val numV = List.length allVecs
          val vecArr = Array.fromList allVecs
          val vecMap =
            let
              fun build (i, m) =
                if i >= numV then m
                else build (i + 1, vmInsert (m, Array.sub (vecArr, i), i))
            in
              build (0, VMLeaf)
            end

          val gProd = Array.tabulate (numV, fn i =>
            Array.tabulate (numV, fn j => evalBilinVec (gRed, Array.sub (vecArr, i), Array.sub (vecArr, j))))
          val eProds = List.map (fn er =>
            Array.tabulate (numV, fn i =>
              Array.tabulate (numV, fn j => evalBilinVec (er, Array.sub (vecArr, i), Array.sub (vecArr, j))))) extraRed

          fun gP (i, j) = Array.sub (Array.sub (gProd, i), j)

          (* Compute canonical fingerprint ids *)
          val rawFps = Array.tabulate (numV, fn i =>
            let
              val hist = buildHistogram (sortFpPairs (List.tabulate (numV, fn j => (gP (j, j), gP (i, j)))))
              val eDiags = List.map (fn ep => Array.sub (Array.sub (ep, i), i)) eProds
            in
              (hist, eDiags)
            end)
          fun sameFp ((h1, e1), (h2, e2)) = h1 = h2 andalso e1 = e2
          val fpIds = Array.array (numV, 0)
          val () =
            let
              val tbl : ((fp_key list * IntInf.int list) * int) list ref = ref []
              val nextId = ref 0
              fun assign i =
                if i >= numV then ()
                else
                  let
                    val fp = Array.sub (rawFps, i)
                    fun find [] = NONE
                      | find ((k, id) :: rest) = if sameFp (k, fp) then SOME id else find rest
                    val id =
                      case find (!tbl) of
                        SOME x => x
                      | NONE =>
                          let val x = !nextId in
                            nextId := x + 1;
                            tbl := (fp, x) :: !tbl;
                            x
                          end
                  in
                    Array.update (fpIds, i, id);
                    assign (i + 1)
                  end
            in
              assign 0
            end

          val (baseIdx, adjBase, detBase) = pickBase (n, vecArr, vecMap, gRed)
          val isStdBase = detBase = oneI andalso
            let
              fun chk i =
                if i >= n then true
                else
                  let val v = Array.sub (vecArr, Array.sub (baseIdx, i)) in
                    Vector.sub (v, i) = oneI andalso
                    evalQuadVec (gRed, v) = IntMat.sub (gRed, i, i) andalso
                    let
                      fun zeros j =
                        if j >= n then true
                        else if j <> i andalso Vector.sub (v, j) <> zeroI then false
                        else zeros (j + 1)
                    in
                      zeros 0 andalso chk (i + 1)
                    end
                  end
            in
              chk 0
            end

          fun checkExtraAll (u, w, b1, b2) =
            let
              fun loop [] = true
                | loop (ep :: rest) =
                    Array.sub (Array.sub (ep, u), w) = Array.sub (Array.sub (ep, b1), b2) andalso
                    Array.sub (Array.sub (ep, w), u) = Array.sub (Array.sub (ep, b2), b1) andalso
                    loop rest
            in
              loop eProds
            end

          fun checkMatFromW (wCols : int array) : IntMat.t option =
            let
              val wMat = IntMat.fromCols (Vector.tabulate (n, fn j => Array.sub (vecArr, Array.sub (wCols, j))))
              val mOpt =
                if isStdBase then SOME wMat
                else
                  let
                    val numMat = IntMat.mul (wMat, adjBase)
                    fun allDiv (i, j) =
                      if i >= n then true
                      else if j >= n then allDiv (i + 1, 0)
                      else if IntInf.rem (IntMat.sub (numMat, i, j), detBase) <> zeroI then false
                      else allDiv (i, j + 1)
                  in
                    if allDiv (0, 0) then
                      SOME (IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numMat, i, j), detBase)))
                    else NONE
                  end
            in
              case mOpt of
                NONE => NONE
              | SOME m =>
                  let
                    val mt = IntMat.transpose m
                    val okG = IntMat.mul (mt, IntMat.mul (gRed, m)) = gRed
                    val okE = List.all (fn er => IntMat.mul (mt, IntMat.mul (er, m)) = er) extraRed
                  in
                    if okG andalso okE then SOME m else NONE
                  end
            end

          fun makePerm (m : IntMat.t) : int array =
            Array.tabulate (numV, fn i =>
              let val mv = matVecMul (m, Array.sub (vecArr, i)) in
                case vmLookup (vecMap, mv) of
                  SOME idx => idx
                | NONE => MathError.raiseError (MathError.Domain, "Lattice.qfAuto", "internal permutation miss")
              end)

          fun computeOrbit (seed : int, perms : int array list) : bool array =
            let
              val orb = Array.array (numV, false)
              val () = Array.update (orb, seed, true)
              fun bfs [] = ()
                | bfs (q :: qs) =
                    let
                      fun applyPerms ([], nq) = nq
                        | applyPerms (p :: ps, nq) =
                            let val nxt = Array.sub (p, q) in
                              if Array.sub (orb, nxt) then applyPerms (ps, nq)
                              else (Array.update (orb, nxt, true); applyPerms (ps, nxt :: nq))
                            end
                      val added = applyPerms (perms, [])
                    in
                      bfs (added @ qs)
                    end
            in
              bfs [seed];
              orb
            end

          val gens : (IntMat.t * int array) list ref = ref []
          val order = ref oneI

          fun solveLevel level =
            if level < 0 then ()
            else
              let
                val bLev = Array.sub (baseIdx, level)
                val orbit = ref (computeOrbit (bLev, List.map #2 (!gens)))
                val rejected = Array.array (numV, false)
                val wArr = Array.tabulate (n, fn j => Array.sub (baseIdx, j))

                (* Initial candidate lists for k >= level given w[0..level-1] = b[0..level-1] *)
                fun initCands k =
                  let
                    val bk = Array.sub (baseIdx, k)
                    val fpk = Array.sub (fpIds, bk)
                    fun ok x =
                      Array.sub (fpIds, x) = fpk andalso
                      let
                        fun loopJ j =
                          if j >= level then true
                          else
                            let val bj = Array.sub (baseIdx, j) in
                              gP (x, bj) = gP (bk, bj) andalso checkExtraAll (x, bj, bk, bj) andalso loopJ (j + 1)
                            end
                      in
                        loopJ 0
                      end
                    fun collect (x, acc) =
                      if x < 0 then acc
                      else if ok x then collect (x - 1, x :: acc)
                      else collect (x - 1, acc)
                  in
                    collect (numV - 1, [])
                  end

                val candsLevel = initCands level
                val candsAbove = Vector.tabulate (n, fn k => if k > level then initCands k else [])

                fun filterAbove (k : int, uk : int, curCands : int list vector) : int list vector option =
                  let
                    val bk = Array.sub (baseIdx, k)
                    fun go (j, acc) =
                      if j >= n then SOME (Vector.fromList (List.rev acc))
                      else if j <= k then go (j + 1, [] :: acc)
                      else
                        let
                          val bj = Array.sub (baseIdx, j)
                          val reqG = gP (bj, bk)
                          val filtered = List.filter (fn x =>
                            gP (x, uk) = reqG andalso checkExtraAll (x, uk, bj, bk)) (Vector.sub (curCands, j))
                        in
                          case filtered of
                            [] => NONE
                          | _ => go (j + 1, filtered :: acc)
                        end
                  in
                    go (0, [])
                  end

                fun searchExt (k : int, curCands : int list vector) : IntMat.t option =
                  if k >= n then checkMatFromW wArr
                  else
                    let
                      fun tryList [] = NONE
                        | tryList (u :: us) =
                            (Array.update (wArr, k, u);
                             case filterAbove (k, u, curCands) of
                               NONE => tryList us
                             | SOME nxtCands =>
                                 case searchExt (k + 1, nxtCands) of
                                   SOME m => SOME m
                                 | NONE => tryList us)
                    in
                      tryList (Vector.sub (curCands, k))
                    end

                fun markOrbitRejected seed =
                  let
                    val orbRej = computeOrbit (seed, List.map #2 (!gens))
                    fun mark i =
                      if i >= numV then ()
                      else (if Array.sub (orbRej, i) then Array.update (rejected, i, true) else (); mark (i + 1))
                  in
                    mark 0
                  end

                fun scanCands [] = ()
                  | scanCands (v :: vs) =
                      if Array.sub (!orbit, v) orelse Array.sub (rejected, v) then scanCands vs
                      else
                        let
                          val () = Array.update (wArr, level, v)
                          val extRes =
                            case filterAbove (level, v, candsAbove) of
                              NONE => NONE
                            | SOME nxtCands => searchExt (level + 1, nxtCands)
                        in
                          case extRes of
                            SOME m =>
                              let val perm = makePerm m in
                                gens := (m, perm) :: !gens;
                                orbit := computeOrbit (bLev, List.map #2 (!gens));
                                scanCands vs
                              end
                          | NONE =>
                              (markOrbitRejected v;
                               scanCands vs)
                        end

                val () = scanCands candsLevel
                val orbArr = !orbit
                fun countTrue (i, acc) =
                  if i >= numV then acc
                  else if Array.sub (orbArr, i) then countTrue (i + 1, acc + 1)
                  else countTrue (i + 1, acc)
                val orbSize = countTrue (0, 0)
              in
                order := IntInf.* (!order, IntInf.fromInt orbSize);
                solveLevel (level - 1)
              end

          val () = solveLevel (n - 1)
          val origGens = List.map (fn (m, _) => IntMat.mul (lllU, IntMat.mul (m, lllUInv))) (List.rev (!gens))
        in
          {order = !order, generators = origGens}
        end
    end

  fun qfAutoExport (grp : auto_group, format : string) : string =
    let
      val fmt = String.map Char.toLower format
      fun fmtInt x =
        if IntInf.< (x, zeroI) then "-" ^ IntInf.toString (IntInf.abs x)
        else IntInf.toString x
      fun fmtGapMat m =
        let
          val r = IntMat.rows m
          val c = IntMat.cols m
          fun fmtRow i =
            "[" ^ String.concatWith "," (List.tabulate (c, fn j => fmtInt (IntMat.sub (m, i, j)))) ^ "]"
        in
          "[" ^ String.concatWith "," (List.tabulate (r, fmtRow)) ^ "]"
        end
      fun fmtMagmaMat m =
        let
          val r = IntMat.rows m
          val c = IntMat.cols m
          val entries = List.concat (List.tabulate (r, fn i =>
            List.tabulate (c, fn j => fmtInt (IntMat.sub (m, i, j)))))
        in
          "[" ^ String.concatWith "," entries ^ "]"
        end
    in
      if fmt = "gap" then
        case #generators grp of
          [] => "Group([])"
        | gs => "Group([" ^ String.concatWith "," (List.map fmtGapMat gs) ^ "])"
      else if fmt = "magma" then
        let
          val dim =
            case #generators grp of
              [] => 1
            | g :: _ => IntMat.rows g
        in
          case #generators grp of
            [] => "MatrixGroup<" ^ Int.toString dim ^ ", IntegerRing() | >"
          | gs => "MatrixGroup<" ^ Int.toString dim ^ ", IntegerRing() | " ^
                  String.concatWith ", " (List.map fmtMagmaMat gs) ^ ">"
        end
      else
        MathError.raiseError (MathError.Domain, "Lattice.qfAutoExport", "format must be \"gap\" or \"magma\"")
    end

  fun qfIsomInit (gram : IntMat.t, maxNormOpt : IntInf.int option) : isom_data =
    let
      val n = checkSymmetricSquare ("Lattice.qfIsomInit", gram)
      val _ = exactCholeskyRat ("Lattice.qfIsomInit", gram)
      val () =
        case maxNormOpt of
          SOME b =>
            if IntInf.<= (b, zeroI) then
              MathError.raiseError (MathError.Domain, "Lattice.qfIsomInit", "maxNormOpt must be positive")
            else ()
        | NONE => ()
      val detG = IntMat.det gram
      val snfG = IntMat.snf gram
    in
      if n = 0 then
        {dim = 0, origGram = gram, lllU = IntMat.zero (0, 0), redGram = gram,
         detGram = oneI, snfGram = Vector.fromList [], maxNorm = zeroI,
         vecs = Array.fromList [], gProd = Array.fromList [], fps = Array.fromList [],
         baseIdx = Array.fromList [], adjBase = IntMat.zero (0, 0), detBase = oneI}
      else
        let
          val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
          val {u = lllU, redGram = gRed, ...} = lllGramInternal ("Lattice.qfIsomInit", delta, gram)
          val (allVecs, maxN) = collectSpanningVecs (gRed, maxNormOpt)
          val () =
            if List.length allVecs < n orelse
               IntMat.rank (IntMat.fromCols (Vector.fromList allVecs)) < n then
              MathError.raiseError (MathError.Domain, "Lattice.qfIsomInit",
                "vectors up to maxNormOpt do not span the lattice")
            else ()
          val numV = List.length allVecs
          val vecArr = Array.fromList allVecs
          val vecMap =
            let
              fun build (i, m) =
                if i >= numV then m
                else build (i + 1, vmInsert (m, Array.sub (vecArr, i), i))
            in
              build (0, VMLeaf)
            end
          val gProd = Array.tabulate (numV, fn i =>
            Array.tabulate (numV, fn j => evalBilinVec (gRed, Array.sub (vecArr, i), Array.sub (vecArr, j))))
          val fps = Array.tabulate (numV, fn i =>
            buildHistogram (sortFpPairs (List.tabulate (numV, fn j =>
              (Array.sub (Array.sub (gProd, j), j), Array.sub (Array.sub (gProd, i), j))))))
          val (baseIdx, adjBase, detBase) = pickBase (n, vecArr, vecMap, gRed)
        in
          {dim = n, origGram = gram, lllU = lllU, redGram = gRed,
           detGram = detG, snfGram = snfG, maxNorm = maxN,
           vecs = vecArr, gProd = gProd, fps = fps,
           baseIdx = baseIdx, adjBase = adjBase, detBase = detBase}
        end
    end

  fun qfIsom (data : isom_data, g2 : IntMat.t) : IntMat.t option =
    let
      val n2 = checkSymmetricSquare ("Lattice.qfIsom", g2)
      val _ = exactCholeskyRat ("Lattice.qfIsom", g2)
      val n = #dim data
    in
      if n2 <> n then NONE
      else if n = 0 then SOME (IntMat.zero (0, 0))
      else if IntMat.det g2 <> #detGram data then NONE
      else if IntMat.snf g2 <> #snfGram data then NONE
      else
        let
          val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
          val {u = u2, redGram = g2Red, ...} = lllGramInternal ("Lattice.qfIsom", delta, g2)
          val {vectors = half2, ...} = qfMinim {gram = g2Red, boundOpt = SOME (#maxNorm data), maxVecsOpt = NONE}
          val allVecs2 = List.foldr (fn (v, acc) => v :: negVec v :: acc) [] half2
          val numV = Array.length (#vecs data)
        in
          if List.length allVecs2 <> numV then NONE
          else
            let
              val vecArr2 = Array.fromList allVecs2
              val gProd2 = Array.tabulate (numV, fn i =>
                Array.tabulate (numV, fn j => evalBilinVec (g2Red, Array.sub (vecArr2, i), Array.sub (vecArr2, j))))
              val fps2 = Array.tabulate (numV, fn i =>
                buildHistogram (sortFpPairs (List.tabulate (numV, fn j =>
                  (Array.sub (Array.sub (gProd2, j), j), Array.sub (Array.sub (gProd2, i), j))))))
              (* Quick multiset check of fingerprints *)
              fun sortFps arr =
                let
                  val lst = List.tabulate (numV, fn i => Array.sub (arr, i))
                  fun merge ([], bs) = bs
                    | merge (xs, []) = xs
                    | merge (x :: xr, y :: yr) =
                        if cmpFpList (x, y) <> GREATER then x :: merge (xr, y :: yr)
                        else y :: merge (x :: xr, yr)
                  fun msort [] = []
                    | msort [x] = [x]
                    | msort l =
                        let val len = List.length l in
                          merge (msort (List.take (l, len div 2)), msort (List.drop (l, len div 2)))
                        end
                in
                  msort lst
                end
              val s1 = sortFps (#fps data)
              val s2 = sortFps fps2
              fun eqFps ([], []) = true
                | eqFps (a :: al, b :: bl) = a = b andalso eqFps (al, bl)
                | eqFps _ = false
            in
              if not (eqFps (s1, s2)) then NONE
              else
                let
                  val gProd1 = #gProd data
                  val fps1 = #fps data
                  val baseIdx = #baseIdx data
                  val adjBase = #adjBase data
                  val detBase = #detBase data
                  val g1Red = #redGram data
                  val u1 = #lllU data
                  val u2Inv = invUnimodular u2

                  fun gP1 (i, j) = Array.sub (Array.sub (gProd1, i), j)
                  fun gP2 (i, j) = Array.sub (Array.sub (gProd2, i), j)

                  val initCands = Vector.tabulate (n, fn k =>
                    let
                      val fpTarget = Array.sub (fps1, Array.sub (baseIdx, k))
                      fun collect (x, acc) =
                        if x < 0 then acc
                        else if Array.sub (fps2, x) = fpTarget then collect (x - 1, x :: acc)
                        else collect (x - 1, acc)
                    in
                      collect (numV - 1, [])
                    end)

                  val wArr = Array.array (n, 0)

                  fun filterAbove (k : int, uk : int, curCands : int list vector) : int list vector option =
                    let
                      val bk = Array.sub (baseIdx, k)
                      fun go (j, acc) =
                        if j >= n then SOME (Vector.fromList (List.rev acc))
                        else if j <= k then go (j + 1, [] :: acc)
                        else
                          let
                            val bj = Array.sub (baseIdx, j)
                            val reqG = gP1 (bj, bk)
                            val filtered = List.filter (fn x => gP2 (x, uk) = reqG) (Vector.sub (curCands, j))
                          in
                            case filtered of
                              [] => NONE
                            | _ => go (j + 1, filtered :: acc)
                          end
                    in
                      go (0, [])
                    end

                  fun checkLeaf () : IntMat.t option =
                    let
                      val wMat = IntMat.fromCols (Vector.tabulate (n, fn j => Array.sub (vecArr2, Array.sub (wArr, j))))
                      val numMat = IntMat.mul (wMat, adjBase)
                      fun allDiv (i, j) =
                        if i >= n then true
                        else if j >= n then allDiv (i + 1, 0)
                        else if IntInf.rem (IntMat.sub (numMat, i, j), detBase) <> zeroI then false
                        else allDiv (i, j + 1)
                    in
                      if not (allDiv (0, 0)) then NONE
                      else
                        let
                          val pMat = IntMat.tabulate (n, n, fn (i, j) =>
                            IntInf.quot (IntMat.sub (numMat, i, j), detBase))
                          val detP = IntMat.det pMat
                        in
                          if IntInf.abs detP <> oneI then NONE
                          else if IntMat.mul (IntMat.transpose pMat, IntMat.mul (g2Red, pMat)) <> g1Red then NONE
                          else
                            let
                              val mMat = invUnimodular pMat
                              val uTotal = IntMat.mul (u1, IntMat.mul (mMat, u2Inv))
                            in
                              if IntMat.mul (IntMat.transpose uTotal, IntMat.mul (#origGram data, uTotal)) = g2 then
                                SOME uTotal
                              else NONE
                            end
                        end
                    end

                  fun search (k : int, curCands : int list vector) : IntMat.t option =
                    if k >= n then checkLeaf ()
                    else
                      let
                        fun tryList [] = NONE
                          | tryList (u :: us) =
                              (Array.update (wArr, k, u);
                               case filterAbove (k, u, curCands) of
                                 NONE => tryList us
                               | SOME nxt =>
                                   case search (k + 1, nxt) of
                                     SOME uMat => SOME uMat
                                   | NONE => tryList us)
                      in
                        tryList (Vector.sub (curCands, k))
                      end
                in
                  search (0, initCands)
                end
            end
        end
    end

  fun qfOrbits (grp : auto_group, vecs : IntInf.int vector list) : IntInf.int vector list list =
    let
      val gens = #generators grp
      val expectedDimOpt =
        case gens of
          g0 :: _ =>
            let val d = IntMat.rows g0 in
              List.app (fn g =>
                if IntMat.rows g <> d orelse IntMat.cols g <> d then
                  MathError.raiseError (MathError.DimensionMismatch, "Lattice.qfOrbits",
                    "generator matrices must be square with matching dimension")
                else ()) gens;
              SOME d
            end
        | [] =>
            (case vecs of
               [] => NONE
             | v0 :: _ => SOME (Vector.length v0))
      val () =
        case expectedDimOpt of
          NONE => ()
        | SOME d =>
            List.app (fn v =>
              if Vector.length v <> d then
                MathError.raiseError (MathError.DimensionMismatch, "Lattice.qfOrbits",
                  "vector length does not match group dimension")
              else ()) vecs
    in
      case vecs of
        [] => []
      | _ =>
          let
            val targetSet =
              List.foldl (fn (v, m) => vmInsert (m, v, true)) VMLeaf vecs
            fun orbitOf (seed : IntInf.int vector, globalSeen : bool vec_map)
                : IntInf.int vector list * bool vec_map =
              let
                fun bfs ([], localSeen, acc) = (List.rev acc, localSeen)
                  | bfs (q :: qs, localSeen, acc) =
                      let
                        fun step ([], lSeen, nq) = (lSeen, nq)
                          | step (g :: gs, lSeen, nq) =
                              let
                                val nxt = matVecMul (g, q)
                              in
                                case vmLookup (lSeen, nxt) of
                                  SOME _ => step (gs, lSeen, nq)
                                | NONE => step (gs, vmInsert (lSeen, nxt, true), nxt :: nq)
                              end
                        val (lSeen', added) = step (gens, localSeen, [])
                        val acc' =
                          case vmLookup (targetSet, q) of
                            SOME true => q :: acc
                          | _ => acc
                      in
                        bfs (added @ qs, lSeen', acc')
                      end
              in
                bfs ([seed], vmInsert (globalSeen, seed, true), [])
              end
            fun partition ([], _, orbits) = List.rev orbits
              | partition (v :: vs, seen, orbits) =
                  case vmLookup (seen, v) of
                    SOME true => partition (vs, seen, orbits)
                  | _ =>
                      let val (orb, seen') = orbitOf (v, seen) in
                        partition (vs, seen', orb :: orbits)
                      end
          in
            partition (vecs, VMLeaf, [])
          end
    end

  (* ---- Perfection rank (`qfPerfection`) ---- *)

  fun qfPerfection (gram : IntMat.t) : int =
    let
      val n = checkSymmetricSquare ("Lattice.qfPerfection", gram)
      val _ = exactCholeskyRat ("Lattice.qfPerfection", gram)
    in
      if n = 0 then 0
      else
        let
          val {vectors, ...} = qfMinim {gram = gram, boundOpt = NONE, maxVecsOpt = NONE}
          val symDim = (n * (n + 1)) div 2
          (* Incremental RREF over Q (or Z) on rows of length symDim *)
          val pivots : (int * Rational.t vector) list ref = ref []
          val rank = ref 0

          fun vecToSymRow (v : IntInf.int vector) : Rational.t vector =
            let
              val arr = Array.array (symDim, Rational.zero)
              val idx = ref 0
              fun fillI i =
                if i >= n then ()
                else
                  let
                    val vi = Vector.sub (v, i)
                    fun fillJ j =
                      if j >= n then ()
                      else
                        (Array.update (arr, !idx, Rational.fromIntInf (IntInf.* (vi, Vector.sub (v, j))));
                         idx := !idx + 1;
                         fillJ (j + 1))
                  in
                    fillJ i;
                    fillI (i + 1)
                  end
            in
              fillI 0;
              Array.vector arr
            end

          fun insertRow (v : IntInf.int vector) : unit =
            if !rank >= symDim then ()
            else
              let
                val row = Array.tabulate (symDim, fn j => Vector.sub (vecToSymRow v, j))
                fun reduceWith [] = ()
                  | reduceWith ((pCol, pRow) :: rest) =
                      let val factor = Array.sub (row, pCol) in
                        if Rational.isZero factor then reduceWith rest
                        else
                          let
                            fun subLoop j =
                              if j >= symDim then ()
                              else
                                (Array.update (row, j, Rational.- (Array.sub (row, j),
                                  Rational.* (factor, Vector.sub (pRow, j))));
                                 subLoop (j + 1))
                          in
                            subLoop pCol;
                            reduceWith rest
                          end
                      end
                val () = reduceWith (!pivots)
                fun findPiv j =
                  if j >= symDim then NONE
                  else if not (Rational.isZero (Array.sub (row, j))) then SOME j
                  else findPiv (j + 1)
              in
                case findPiv 0 of
                  NONE => ()
                | SOME pCol =>
                    let
                      val invP = Rational.inv (Array.sub (row, pCol))
                      val normRow = Vector.tabulate (symDim, fn j =>
                        if j < pCol then Rational.zero
                        else Rational.* (invP, Array.sub (row, j)))
                    in
                      pivots := !pivots @ [(pCol, normRow)];
                      rank := !rank + 1
                    end
              end
        in
          List.app insertRow vectors;
          !rank
        end
    end
end
