(* Thue Diophantine equation solver `F(x, y) = a` (`deg F >= 1`) using
   Baker-Matveev linear forms in logarithms, Bilu-Hanrot LLL reduction, and
   `Bnf` unit/norm computations for irreducible forms of degree >= 3, binary
   quadratic forms for degree 2, and resultant elimination for reducible forms.

   Implements: THUE *)

structure Thue :> THUE =
struct
  (* ---- Types ---- *)

  datatype kind =
      LinearKind of IntPoly.t
    | QuadraticNegKind of IntPoly.t
    | QuadraticPosKind of IntPoly.t
    | ReducibleKind of {
        origPoly : IntPoly.t,
        content : IntInf.int,
        factors : (IntPoly.t * int) list,
        unconditional : bool
      }
    | IrreducibleKind of {
        origPoly : IntPoly.t,
        monicPoly : IntPoly.t,
        lead : IntInf.int,
        bnf : Bnf.t,
        r1 : int,
        r2 : int,
        roots : ComplexBall.t vector,
        sepDelta : RealBall.t,
        minIm : RealBall.t
      }

  type t = {
    status : MathError.grh_status,
    kind : kind
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val fourI : IntInf.int = IntInf.fromInt 4

  fun lllCols (opts : {delta : Rational.t, removeDeps : bool}) (basisCols : IntMat.t) : IntMat.t =
    IntMat.transpose (Lattice.lll opts (IntMat.transpose basisCols))

  (* ---- General binary form and polynomial helpers ---- *)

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

  fun roundBallNearest (b : RealBall.t) : IntInf.int option =
    case RealBall.roundInt b of
      SOME n => SOME n
    | NONE =>
        if not (RealBall.isFinite b) then NONE
        else
          let val m = RealBall.mid b in
            case BigFloat.classOf m of
              BigFloat.ClassZero => SOME zeroI
            | BigFloat.ClassFinite => SOME (BigFloat.roundInt m)
            | _ => NONE
          end

  fun evalHomog (poly : IntPoly.t, x : IntInf.int, y : IntInf.int) : IntInf.int =
    let
      val d = IntPoly.degree poly
      fun go (i : int, yPow : IntInf.int, xPow : IntInf.int vector, acc : IntInf.int) : IntInf.int =
        if i < 0 then acc
        else
          let
            val ci = IntPoly.coeff (poly, i)
            val term = IntInf.* (ci, IntInf.* (Vector.sub (xPow, i), yPow))
          in
            go (i - 1, IntInf.* (yPow, y), xPow, IntInf.+ (acc, term))
          end
      val xPows =
        let
          val arr = Array.array (d + 1, oneI)
          fun fill i =
            if i > d then Array.vector arr
            else (Array.update (arr, i, IntInf.* (Array.sub (arr, i - 1), x)); fill (i + 1))
        in
          fill 1
        end
    in
      go (d, oneI, xPows, zeroI)
    end

  (* Evaluate F(x, y) as IntPoly.t in x for fixed integer y *)
  fun evalAtY (poly : IntPoly.t, y : IntInf.int) : IntPoly.t =
    let
      val d = IntPoly.degree poly
      val arr = Array.array (d + 1, zeroI)
      fun fill (i, yPow) =
        if i < 0 then ()
        else
          (Array.update (arr, i, IntInf.* (IntPoly.coeff (poly, i), yPow));
           fill (i - 1, IntInf.* (yPow, y)))
    in
      fill (d, oneI);
      IntPoly.fromCoeffs (Array.vector arr)
    end

  fun intRootsOfPoly (p : IntPoly.t) : IntInf.int list =
    if IntPoly.isZero p then []
    else
      let
        val d = IntPoly.degree p
      in
        if d <= 0 then []
        else if d = 1 then
          let
            val a = IntPoly.coeff (p, 1)
            val b = IntPoly.coeff (p, 0)
            val (q, r) = IntInf.quotRem (IntInf.~ b, a)
          in
            if r = zeroI then [q] else []
          end
        else
          let
            val (_, facs) = PolyFactor.factorIntPoly p
          in
            List.mapPartial (fn (fac, _) =>
              if IntPoly.degree fac = 1 then
                let
                  val a = IntPoly.coeff (fac, 1)
                  val b = IntPoly.coeff (fac, 0)
                  val (q, r) = IntInf.quotRem (IntInf.~ b, a)
                in
                  if r = zeroI then SOME q else NONE
                end
              else NONE) facs
          end
      end

  fun sortDedupPairs (ps : (IntInf.int * IntInf.int) list) : (IntInf.int * IntInf.int) list =
    let
      fun cmp ((x1, y1), (x2, y2)) =
        case IntInf.compare (x1, x2) of
          EQUAL => IntInf.compare (y1, y2)
        | ord => ord
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              LESS => a :: merge (as0, b :: bs0)
            | GREATER => b :: merge (a :: as0, bs0)
            | EQUAL => a :: merge (as0, bs0)
      fun msort [] = []
        | msort [x] = [x]
        | msort l = let val (a, b) = split l in merge (msort a, msort b) end
    in
      msort ps
    end

  fun signedDivisors (n : IntInf.int, facOpt : FactorInt.factorization option) : IntInf.int list =
    let
      val posDs =
        case facOpt of
          NONE => FactorInt.divisors n
        | SOME {factors, ...} =>
            let
              val lst = List.foldl (fn ((p, e), acc) =>
                let
                  fun addP (k, pPow, out) =
                    if k > e then out
                    else addP (k + 1, IntInf.* (pPow, p),
                      List.map (fn d => IntInf.* (d, pPow)) acc @ out)
                in
                  addP (0, oneI, [])
                end) [oneI] factors
            in
              Vector.fromList lst
            end
    in
      Vector.foldr (fn (d, acc) => d :: IntInf.~ d :: acc) [] posDs
    end

  (* ---- Initialization ---- *)

  fun init {poly : IntPoly.t, unconditional : bool} : t =
    let
      val d = IntPoly.degree poly
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "Thue.init",
          "defining polynomial must have degree >= 1")
      else
        let
          val (content, facs) = PolyFactor.factorIntPoly poly
          val isSingleIrred =
            case facs of
              [(f, 1)] => IntPoly.degree f = d
            | _ => false
        in
          if not isSingleIrred then
            {
              status = MathError.Unconditional,
              kind = ReducibleKind {origPoly = poly, content = content, factors = facs,
                                    unconditional = unconditional}
            }
          else if d = 1 then
            {status = MathError.Unconditional, kind = LinearKind poly}
          else if d = 2 then
            let
              val disc = IntPoly.disc poly
            in
              if IntInf.< (disc, zeroI) then
                {status = MathError.Unconditional, kind = QuadraticNegKind poly}
              else
                {status = MathError.Unconditional, kind = QuadraticPosKind poly}
            end
          else
            let
              val lc = IntPoly.lead poly
              val monPol = if lc = oneI then poly else IntPoly.toMonic poly
              val wp = 192
              val bnf0 = Bnf.init {poly = monPol, prec = wp, tech = NONE}
              val bnf = if unconditional then Bnf.certify bnf0 else bnf0
              val k = Bnf.nf bnf
              val (r1, r2) = Nf.sign k
              val rtsVec = Nf.roots k
              (* Collect all n complex roots: r1 real, then r2 pairs (z, conj z) *)
              val allRoots = Vector.tabulate (d, fn idx =>
                if idx < r1 then Vector.sub (rtsVec, idx)
                else
                  let
                    val pIdx = (idx - r1) div 2
                    val z = Vector.sub (rtsVec, r1 + pIdx)
                  in
                    if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                  end)
              val sepDelta =
                let
                  fun minDiff (i, j, best) =
                    if i >= d then best
                    else if j >= d then minDiff (i + 1, i + 2, best)
                    else
                      let
                        val dist = ComplexBall.abs wp (ComplexBall.sub wp
                          (Vector.sub (allRoots, i), Vector.sub (allRoots, j)))
                        val halfD = RealBall.mul2Exp (dist, IntInf.fromInt ~1)
                      in
                        minDiff (i, j + 1, RealBall.min wp (best, halfD))
                      end
                in
                  minDiff (0, 1, RealBall.fromInt 1000000)
                end
              val minIm =
                if r2 = 0 then RealBall.fromInt 1000000
                else
                  let
                    fun minI (i, best) =
                      if i >= r2 then best
                      else
                        let val imA = RealBall.abs (ComplexBall.im (Vector.sub (rtsVec, r1 + i))) in
                          minI (i + 1, RealBall.min wp (best, imA))
                        end
                  in
                    minI (0, RealBall.fromInt 1000000)
                  end
            in
              {
                status = Bnf.status bnf,
                kind = IrreducibleKind {
                  origPoly = poly,
                  monicPoly = monPol,
                  lead = lc,
                  bnf = bnf,
                  r1 = r1,
                  r2 = r2,
                  roots = allRoots,
                  sepDelta = sepDelta,
                  minIm = minIm
                }
              }
            end
        end
    end

  fun status (th : t) : MathError.grh_status = #status th

  (* ---- Reducible solver via resultant elimination ---- *)

  fun solveReducible (origPoly : IntPoly.t, content : IntInf.int,
                      factors : (IntPoly.t * int) list,
                      unconditional : bool,
                      rhs : IntInf.int,
                      facOpt : FactorInt.factorization option) : (IntInf.int * IntInf.int) list =
    if rhs = zeroI then
      (* Check if any factor has a rational root -> infinitely many solutions *)
      if List.exists (fn (f, _) => IntPoly.degree f = 1) factors then
        MathError.raiseError (MathError.Domain, "Thue.solve",
          "reducible form has infinitely many solutions for rhs = 0")
      else [(zeroI, zeroI)]
    else if IntInf.rem (rhs, content) <> zeroI then []
    else
      let
        val rhsRem = IntInf.quot (rhs, content)
      in
        case factors of
          [(f1, m1)] =>
            (* Power of a single irreducible factor: F = content * f1^m1 *)
            let
              val sgnR = if IntInf.< (rhsRem, zeroI) then ~1 else 1
              val absR = IntInf.abs rhsRem
              val rt = MathBits.sqrtnInt (absR, m1)
            in
              if powInf (rt, m1) <> absR then []
              else if sgnR < 0 andalso m1 mod 2 = 0 then []
              else
                let
                  val targets = if m1 mod 2 = 0 then [rt, IntInf.~ rt]
                                else [if sgnR < 0 then IntInf.~ rt else rt]
                  val subTh = init {poly = f1, unconditional = unconditional}
                in
                  sortDedupPairs (List.concat (List.map (fn t => solve (subTh, t, NONE)) targets))
                end
            end
        | (f1, m1) :: (f2, m2) :: _ =>
            (* Two distinct coprime factors f1, f2: Res_x(F1(x, y) - d1, F2(x, y) - d2) = 0 *)
            let
              val facUse = if IntInf.abs content = oneI then facOpt else NONE
              val divs = signedDivisors (rhsRem, facUse)
              val degResBound = IntPoly.degree f1 * IntPoly.degree f2 + 2
              fun solveForPair (d1 : IntInf.int, d2 : IntInf.int, acc) =
                let
                  (* Interpolate Res_x(F1(x, y) - d1, F2(x, y) - d2) as a polynomial in y *)
                  val xs = Vector.tabulate (degResBound + 1, fn i => Rational.fromInt i)
                  val ys = Vector.tabulate (degResBound + 1, fn i =>
                    let
                      val yVal = IntInf.fromInt i
                      val p1 = IntPoly.sub (evalAtY (f1, yVal), IntPoly.const d1)
                      val p2 = IntPoly.sub (evalAtY (f2, yVal), IntPoly.const d2)
                    in
                      Rational.fromIntInf (IntPoly.resultant (p1, p2))
                    end)
                  val resRat = RatPoly.interpolate (xs, ys)
                  val (resInt, _) = RatPoly.clearDenom resRat
                  val yCands = zeroI :: intRootsOfPoly resInt
                in
                  List.foldl (fn (yVal, a2) =>
                    let
                      val pX = IntPoly.sub (evalAtY (origPoly, yVal), IntPoly.const rhs)
                      val xCands = intRootsOfPoly pX
                    in
                      List.foldl (fn (xVal, a3) =>
                        if evalHomog (origPoly, xVal, yVal) = rhs then (xVal, yVal) :: a3
                        else a3) a2 xCands
                    end) acc yCands
                end
              val validPairs = List.concat (List.map (fn d1 =>
                let
                  val d1Pow = powInf (d1, m1)
                in
                  if d1Pow = zeroI orelse IntInf.rem (rhsRem, d1Pow) <> zeroI then []
                  else
                    let val q1 = IntInf.quot (rhsRem, d1Pow) in
                      List.mapPartial (fn d2 =>
                        let val d2Pow = powInf (d2, m2) in
                          if d2Pow <> zeroI andalso IntInf.rem (q1, d2Pow) = zeroI then SOME (d1, d2)
                          else NONE
                        end) divs
                    end
                end) divs)
            in
              sortDedupPairs (List.foldl (fn ((d1, d2), acc) => solveForPair (d1, d2, acc)) [] validPairs)
            end
        | _ => []
      end

  (* ---- Quadratic solver via Qfb ---- *)

  and solveQuadraticNeg (poly : IntPoly.t, rhs : IntInf.int,
                         facOpt : FactorInt.factorization option) : (IntInf.int * IntInf.int) list =
    if rhs = zeroI then [(zeroI, zeroI)]
    else
      let
        val a = IntPoly.coeff (poly, 2)
        val b = IntPoly.coeff (poly, 1)
        val c = IntPoly.coeff (poly, 0)
        val sgnA = if IntInf.< (a, zeroI) then IntInf.~ oneI else oneI
        val gForm = FactorInt.gcd (IntInf.abs a, FactorInt.gcd (IntInf.abs b, IntInf.abs c))
        val scale = IntInf.* (sgnA, gForm)
      in
        if IntInf.rem (rhs, scale) <> zeroI then []
        else
          let
            val rhsPrim = IntInf.quot (rhs, scale)
          in
            if IntInf.< (rhsPrim, zeroI) then []
            else
              let
                val qPrim = Qfb.make (IntInf.quot (a, scale),
                                      IntInf.quot (b, scale),
                                      IntInf.quot (c, scale))
                val (qRed, sl) = Qfb.redSl2 qPrim
                val dPrim = Qfb.disc qRed
                (* Generator J of Aut^+(qRed) in SL_2(Z):
                   dPrim = -4: order 4, J = [[0,-1],[1,0]]
                   dPrim = -3: order 6, J = [[0,-1],[1,1]]
                   otherwise:  order 2, J = -I
                   Since qRed(u) = qPrim(U * u), M = U * J * U^{-1} preserves qPrim. *)
                val (autOrder, j00, j01, j10, j11) =
                  if dPrim = IntInf.fromInt ~4 then (4, zeroI, IntInf.~ oneI, oneI, zeroI)
                  else if dPrim = IntInf.fromInt ~3 then (6, zeroI, IntInf.~ oneI, oneI, oneI)
                  else (2, IntInf.~ oneI, zeroI, zeroI, IntInf.~ oneI)
                val u00 = #u00 sl
                val u01 = #u01 sl
                val u10 = #u10 sl
                val u11 = #u11 sl
                val t00 = IntInf.+ (IntInf.* (u00, j00), IntInf.* (u01, j10))
                val t01 = IntInf.+ (IntInf.* (u00, j01), IntInf.* (u01, j11))
                val t10 = IntInf.+ (IntInf.* (u10, j00), IntInf.* (u11, j10))
                val t11 = IntInf.+ (IntInf.* (u10, j01), IntInf.* (u11, j11))
                val m00 = IntInf.- (IntInf.* (t00, u11), IntInf.* (t01, u10))
                val m01 = IntInf.- (IntInf.* (t01, u00), IntInf.* (t00, u01))
                val m10 = IntInf.- (IntInf.* (t10, u11), IntInf.* (t11, u10))
                val m11 = IntInf.- (IntInf.* (t11, u00), IntInf.* (t10, u01))
                fun expandAut (x : IntInf.int, y : IntInf.int, k : int, acc) =
                  if k >= autOrder then acc
                  else
                    let
                      val nx = IntInf.+ (IntInf.* (m00, x), IntInf.* (m01, y))
                      val ny = IntInf.+ (IntInf.* (m10, x), IntInf.* (m11, y))
                    in
                      expandAut (nx, ny, k + 1, (x, y) :: acc)
                    end
                val divs =
                  if IntInf.abs scale = oneI then
                    (case facOpt of
                       NONE => FactorInt.divisors rhsPrim
                     | SOME _ => Vector.fromList (List.filter (fn d => IntInf.> (d, zeroI))
                                   (signedDivisors (rhsPrim, facOpt))))
                  else FactorInt.divisors rhsPrim
                val sqDivs = Vector.foldr (fn (d, acc) =>
                  let val d2 = IntInf.* (d, d) in
                    if IntInf.rem (rhsPrim, d2) = zeroI then (d, IntInf.quot (rhsPrim, d2)) :: acc
                    else acc
                  end) [] divs
                val allSols = List.concat (List.map (fn (g, nSub) =>
                  let
                    val prims = Qfb.solve (qPrim, nSub, true)
                    val orb = List.foldl (fn ((x, y), acc) => expandAut (x, y, 0, acc)) [] prims
                  in
                    List.map (fn (x, y) => (IntInf.* (g, x), IntInf.* (g, y))) orb
                  end) sqDivs)
              in
                sortDedupPairs (List.filter (fn (x, y) => evalHomog (poly, x, y) = rhs) allSols)
              end
          end
      end

  (* ---- Irreducible solver (deg >= 3): Baker-Matveev + Bilu-Hanrot LLL ---- *)

  and solveIrreducible (origPoly : IntPoly.t, monPol : IntPoly.t, lc : IntInf.int,
                        bnf : Bnf.t, r1 : int, r2 : int,
                        allRoots : ComplexBall.t vector,
                        sepDelta : RealBall.t, minIm : RealBall.t,
                        rhs : IntInf.int,
                        facOpt : FactorInt.factorization option) : (IntInf.int * IntInf.int) list =
    let
      val _ = facOpt
      val d = IntPoly.degree monPol
      val k = Bnf.nf bnf
    in
      if rhs = zeroI then [(zeroI, zeroI)]
      else
        let
          val aPrime = IntInf.* (powInf (lc, d - 1), rhs)
          val absAPrime = IntInf.abs aPrime
          val absAPrimeReal = RealBall.fromIntInf absAPrime
          val wp = 256
          val solsRef : (IntInf.int * IntInf.int) list ref = ref []
          fun addSol (xVal : IntInf.int, yVal : IntInf.int) : unit =
            if evalHomog (origPoly, xVal, yVal) = rhs then
              solsRef := (xVal, yVal) :: (!solsRef)
            else ()
          fun addMonicSol (xBig : IntInf.int, yVal : IntInf.int) : unit =
            let val (q, rem) = IntInf.quotRem (xBig, lc) in
              if rem = zeroI then addSol (q, yVal) else ()
            end
          (* Check y = 0 *)
          val () =
            let
              val (q, rem) = IntInf.quotRem (rhs, lc)
            in
              if rem = zeroI then
                let
                  val absQ = IntInf.abs q
                  val rt = MathBits.sqrtnInt (absQ, d)
                in
                  if powInf (rt, d) = absQ then
                    (if q >= zeroI then addSol (rt, zeroI) else ();
                     if d mod 2 = 0 andalso q >= zeroI then addSol (IntInf.~ rt, zeroI) else ();
                     if d mod 2 = 1 andalso q < zeroI then addSol (IntInf.~ rt, zeroI) else ())
                  else ()
                end
              else ()
            end
          fun checkY (yVal : IntInf.int) : unit =
            if yVal = zeroI then ()
            else
              let
                val pX = IntPoly.sub (evalAtY (origPoly, yVal), IntPoly.const rhs)
                val xRoots = intRootsOfPoly pX
              in
                List.app (fn xv => addSol (xv, yVal)) xRoots
              end
        in
          if r1 = 0 then
            (* Totally complex case: direct elementary bound on |y| *)
            let
              val imProd =
                let
                  fun prod (i, acc) =
                    if i >= d then acc
                    else
                      let val imI = RealBall.abs (ComplexBall.im (Vector.sub (allRoots, i))) in
                        prod (i + 1, RealBall.mul wp (acc, imI))
                      end
                in
                  prod (0, RealBall.fromIntInf (IntInf.abs lc))
                end
              val yMaxBall = RealBall.rootN wp (d, RealBall.divide wp (RealBall.fromIntInf (IntInf.abs rhs), imProd))
              val yMaxInf =
                case RealBall.ceil (RealBall.fromBigFloat (RealBall.upper wp yMaxBall)) of
                  SOME c => IntInf.max (zeroI, c)
                | NONE =>
                    MathError.raiseError (MathError.Precision, "Thue.solve",
                      "failed to bound |y| for totally complex form")
              val () =
                if IntInf.> (yMaxInf, IntInf.fromInt 200000) then
                  MathError.raiseError (MathError.Budget, "Thue.solve",
                    "totally complex Thue search bound exceeds budget")
                else ()
              val yMax = IntInf.toInt yMaxInf
              fun loopY y =
                if y > yMax then ()
                else (checkY (IntInf.fromInt y); checkY (IntInf.fromInt (~y)); loopY (y + 1))
            in
              loopY 1;
              sortDedupPairs (!solsRef)
            end
          else
            (* Real roots present (r1 >= 1, r = r1 + r2 - 1 >= 1) *)
            let
              fun placeToRootIdx (p : int) : int =
                if p < r1 then p else r1 + 2 * (p - r1)
              val minSep = RealBall.min wp (sepDelta, minIm)
              val ySepBall = RealBall.rootN wp (d, RealBall.divide wp
                (RealBall.mul2Exp (absAPrimeReal, oneI), RealBall.powInt wp (minSep, IntInf.fromInt d)))
              val ySep =
                case RealBall.ceil (RealBall.fromBigFloat (RealBall.upper wp ySepBall)) of
                  SOME c => IntInf.max (IntInf.fromInt 2, c)
                | NONE => IntInf.fromInt 500
              val rad0Opt =
                let
                  val rBall = RealBall.rootN wp (d, absAPrimeReal)
                in
                  case RealBall.ceil (RealBall.fromBigFloat (RealBall.upper wp rBall)) of
                    SOME c =>
                      if IntInf.<= (c, IntInf.fromInt 50) then SOME (IntInf.toInt c + 1)
                      else NONE
                  | NONE => NONE
                end
              val reThetaVec = Vector.tabulate (r1 + r2, fn j =>
                ComplexBall.re (Vector.sub (allRoots, placeToRootIdx j)))
              fun checkYNearRoots (yVal : IntInf.int, rad0 : int) : unit =
                let
                  val yBall = RealBall.fromIntInf yVal
                  fun loopPlace p =
                    if p >= r1 + r2 then ()
                    else
                      let
                        val cBall = RealBall.mul wp (Vector.sub (reThetaVec, p), yBall)
                      in
                        (case roundBallNearest cBall of
                           SOME cInt =>
                             let
                               fun loopOff dOff =
                                 if dOff > rad0 then ()
                                 else (addMonicSol (IntInf.+ (cInt, IntInf.fromInt dOff), yVal);
                                       loopOff (dOff + 1))
                             in
                               loopOff (~rad0)
                             end
                         | NONE => checkY yVal);
                        loopPlace (p + 1)
                      end
                in
                  loopPlace 0
                end
              val yDirectCap =
                case rad0Opt of
                  SOME _ => IntInf.min (ySep, IntInf.fromInt 5000)
                | NONE => IntInf.min (ySep, IntInf.fromInt 500)
              val () =
                let
                  val capInt = IntInf.toInt yDirectCap
                  fun loopY y =
                    if y > capInt then ()
                    else
                      let
                        val yI = IntInf.fromInt y
                        val nyI = IntInf.fromInt (~y)
                      in
                        (case rad0Opt of
                           SOME rad0 =>
                             if y <= 100 then (checkY yI; checkY nyI)
                             else (checkYNearRoots (yI, rad0); checkYNearRoots (nyI, rad0))
                         | NONE => (checkY yI; checkY nyI));
                        loopY (y + 1)
                      end
                in
                  loopY 1
                end
              (* Compute norm elements via Bnf.isIntNorm *)
              val muList = Bnf.isIntNorm (bnf, aPrime)
            in
              if List.null muList then sortDedupPairs (!solsRef)
              else
                let
                  (* Always test both +mu and -mu since fundamental units can have norm -1
                     when r1 >= 1, so -1 * prod u_k^{b_k} may still have norm aPrime. *)
                  val betaList =
                    List.concat (List.map (fn mu => [mu, Nf.eltSub (k, Nf.zero k, mu)]) muList)
                  val fus = Bnf.fundUnits bnf
                  val r = r1 + r2 - 1
                  val fuVec = Vector.fromList fus
                  val kWp = Nf.newPrec (k, wp)
                  (* Embeddings at all d roots (matching allRoots order):
                     for i < r1: real root rts[i]; for i >= r1: complex pair *)
                  fun embedAll (x : Nf.elt) : ComplexBall.t vector =
                    let
                      val embs = Nf.eltEmbed wp (kWp, x)
                    in
                      Vector.tabulate (d, fn idx =>
                        if idx < r1 then Vector.sub (embs, idx)
                        else
                          let
                            val pIdx = (idx - r1) div 2
                            val z = Vector.sub (embs, r1 + pIdx)
                          in
                            if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                          end)
                    end
                  val fuEmbs = Vector.map embedAll fuVec
                  (* Upper bound on Weil height of a root or unit *)
                  val fuHeights = Vector.map (fn u => Nf.weilHeight wp (k, u)) fuVec
                  val thetaH = Nf.weilHeight wp (k, Nf.algToBasis (k, RatPoly.x))

                  (* Solve for a specific beta and real root index i0 in 0..r1-1 *)
                  fun solveBetaRoot (beta : Nf.elt, i0 : int) : unit =
                    let
                      val betaEmbs = embedAll beta
                      val betaH = Nf.weilHeight wp (k, beta)
                      val thetaI0 = Vector.sub (allRoots, i0)
                      (* Remaining r embeddings j in 0..r1+r2-1 \ {i0} *)
                      val remPlaces = List.filter (fn j => j <> i0) (List.tabulate (r1 + r2, fn j => j))
                      val remVec = Vector.fromList remPlaces
                      (* Build r x r matrix A_{row, col} = ln |sigma_{rem[row]}(u_{col})| *)
                      val matA = BallLinAlg.realFromRows (Vector.tabulate (r, fn row =>
                        let val rIdx = placeToRootIdx (Vector.sub (remVec, row)) in
                          Vector.tabulate (r, fn col =>
                            RealElem.ln wp (ComplexBall.abs wp (Vector.sub (Vector.sub (fuEmbs, col), rIdx))))
                        end))
                      val onesVec = BallLinAlg.realFromRows (Vector.tabulate (r, fn _ =>
                        Vector.fromList [RealBall.one]))
                      val eyeMat = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
                        Vector.tabulate (r, fn j => if i = j then RealBall.one else RealBall.zero)))
                      val invANormInf =
                        case BallLinAlg.realSolve wp (matA, eyeMat) of
                          SOME invM =>
                            let
                              fun maxRow (i, best) =
                                if i >= r then best
                                else
                                  let
                                    fun rowSum (j, s) =
                                      if j >= r then s
                                      else rowSum (j + 1, s + RealBall.toReal (RealBall.abs (BallLinAlg.realSub (invM, i, j))))
                                  in
                                    maxRow (i + 1, Real.max (best, rowSum (0, 0.0)))
                                  end
                            in
                              Real.max (1.0, maxRow (0, 0.0))
                            end
                        | NONE => 100.0
                      val rhsBeta = BallLinAlg.realFromRows (Vector.tabulate (r, fn row =>
                        let
                          val rIdx = placeToRootIdx (Vector.sub (remVec, row))
                          val diffTh = ComplexBall.abs wp (ComplexBall.sub wp (Vector.sub (allRoots, rIdx), thetaI0))
                          val absB = ComplexBall.abs wp (Vector.sub (betaEmbs, rIdx))
                        in
                          Vector.fromList [RealBall.sub wp (RealElem.ln wp diffTh, RealElem.ln wp absB)]
                        end))
                    in
                      case (BallLinAlg.realSolve wp (matA, onesVec),
                            BallLinAlg.realSolve wp (matA, rhsBeta)) of
                        (SOME deltaMat, SOME etaMat) =>
                          let
                            val deltaVec = Vector.tabulate (r, fn i => BallLinAlg.realSub (deltaMat, i, 0))
                            val etaVec = Vector.tabulate (r, fn i => BallLinAlg.realSub (etaMat, i, 0))
                            (* Choose k0 maximizing |delta_k| *)
                            val k0 =
                              let
                                fun best (idx, bi, bv) =
                                  if idx >= r then bi
                                  else
                                    let val av = RealBall.abs (Vector.sub (deltaVec, idx)) in
                                      if RealBall.provablyGt (av, bv) then best (idx + 1, idx, av)
                                      else best (idx + 1, bi, bv)
                                    end
                              in
                                best (1, 0, RealBall.abs (Vector.sub (deltaVec, 0)))
                              end
                            val deltaK0 = Vector.sub (deltaVec, k0)
                            val etaK0 = Vector.sub (etaVec, k0)
                            val maxDelta = Vector.foldl (fn (dB, acc) =>
                              Real.max (acc, RealBall.toReal (RealBall.abs dB))) 0.0 deltaVec
                            val maxEta = Vector.foldl (fn (eB, acc) =>
                              Real.max (acc, RealBall.toReal (RealBall.abs eB))) 0.0 etaVec
                            (* Choose pair (j1, j2) != i0 in 0..d-1 for Siegel 3-term identity *)
                            val (j1, j2) =
                              if r2 >= 1 then (r1, r1 + 1)
                              else
                                let val others = List.filter (fn j => j <> i0) (List.tabulate (d, fn j => j)) in
                                  (List.nth (others, 0), List.nth (others, 1))
                                end
                            val thJ1 = Vector.sub (allRoots, j1)
                            val thJ2 = Vector.sub (allRoots, j2)
                            (* Constant C_siegel in |Lambda| <= C_siegel * |Y|^{-d} *)
                            val c0Ball =
                              let
                                val prodOthers =
                                  let
                                    fun go (j, acc) =
                                      if j >= d then acc
                                      else if j = i0 then go (j + 1, acc)
                                      else
                                        let
                                          val diff = ComplexBall.abs wp (ComplexBall.sub wp (Vector.sub (allRoots, j), thetaI0))
                                        in
                                          go (j + 1, RealBall.mul wp (acc, RealBall.mul2Exp (diff, IntInf.fromInt ~1)))
                                        end
                                  in
                                    go (0, RealBall.one)
                                  end
                              in
                                RealBall.divide wp (absAPrimeReal, prodOthers)
                              end
                            val cSiegel =
                              let
                                val num = ComplexBall.abs wp (ComplexBall.sub wp (thJ1, thJ2))
                                val d1 = ComplexBall.abs wp (ComplexBall.sub wp (thJ1, thetaI0))
                                val d2 = ComplexBall.abs wp (ComplexBall.sub wp (thJ2, thetaI0))
                                val ratio = RealBall.divide wp (num, RealBall.mul wp (d1, d2))
                              in
                                RealBall.mul wp (RealBall.fromInt 4, RealBall.mul wp (ratio, c0Ball))
                              end
                            val cSiegelReal = Real.max (1.0, RealBall.toReal cSiegel)
                            (* Matveev initial upper bound B0 on max |b_k| (computed in log-space to avoid IEEE overflow) *)
                            val b0Init : IntInf.int =
                              let
                                val dDeg = Real.fromInt (Int.min (d * (d - 1) * (d - 2), 2 * d * (d - 1)))
                                val mTerms = r + 2
                                val a0 = Real.max (0.16, dDeg * (4.0 * RealBall.toReal thetaH + 2.0 * RealBall.toReal betaH + 2.0))
                                val lnAProd = Vector.foldl (fn (hk, acc) =>
                                  acc + Math.ln (Real.max (0.16, dDeg * (2.0 * RealBall.toReal hk)))) (Math.ln a0) fuHeights
                                val aPi = Real.max (0.16, dDeg * 3.14159265359)
                                val lnCMat = Math.ln 1.4
                                  + Real.fromInt (mTerms + 3) * Math.ln 30.0
                                  + 4.5 * Math.ln (Real.fromInt mTerms)
                                  + 2.0 * Math.ln dDeg
                                  + Math.ln (1.0 + Math.ln dDeg)
                                  + lnAProd
                                  + Math.ln aPi
                                val slope = Real.fromInt d / Real.max (1.0e~6, maxDelta)
                                val lnRatio = lnCMat - Math.ln slope
                                val lnEst = lnRatio + Math.ln (2.0 + Real.max (2.30258509, lnRatio))
                                val lnFinal =
                                  if Real.isFinite maxEta andalso maxEta > 0.0 then
                                    Real.max (lnEst, Math.ln (maxEta + 10.0)) + 1.0
                                  else lnEst + 1.0
                                val bLog2 =
                                  if Real.isFinite lnFinal andalso lnFinal > 0.0 then
                                    Int.min (200, Real.ceil (lnFinal / 0.69314718) + 2)
                                  else 160
                              in
                                IntInf.<< (oneI, Word.fromInt (Int.max (8, bLog2)))
                              end
                            (* Cache higher-precision embeddings when candidate |b_k| > 60 *)
                            val dynCacheRef : (int * ComplexBall.t vector * ComplexBall.t vector * ComplexBall.t vector vector) option ref = ref NONE
                            fun getDynData (wpReq : int) =
                              case !dynCacheRef of
                                SOME (wpC, rtsC, bEmbsC, fuEmbsC) =>
                                  if wpC >= wpReq then (wpC, rtsC, bEmbsC, fuEmbsC)
                                  else
                                    let
                                      val kD = Nf.newPrec (k, wpReq)
                                      val rtsRaw = Nf.roots kD
                                      val rtsD = Vector.tabulate (d, fn idx =>
                                        if idx < r1 then Vector.sub (rtsRaw, idx)
                                        else
                                          let
                                            val pIdx = (idx - r1) div 2
                                            val z = Vector.sub (rtsRaw, r1 + pIdx)
                                          in
                                            if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                                          end)
                                      fun embD x =
                                        let val embs = Nf.eltEmbed wpReq (kD, x) in
                                          Vector.tabulate (d, fn idx =>
                                            if idx < r1 then Vector.sub (embs, idx)
                                            else
                                              let
                                                val pIdx = (idx - r1) div 2
                                                val z = Vector.sub (embs, r1 + pIdx)
                                              in
                                                if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                                              end)
                                        end
                                      val bD = embD beta
                                      val fuD = Vector.map embD fuVec
                                      val entry = (wpReq, rtsD, bD, fuD)
                                    in
                                      dynCacheRef := SOME entry;
                                      entry
                                    end
                              | NONE =>
                                  let
                                    val kD = Nf.newPrec (k, wpReq)
                                    val rtsRaw = Nf.roots kD
                                    val rtsD = Vector.tabulate (d, fn idx =>
                                      if idx < r1 then Vector.sub (rtsRaw, idx)
                                      else
                                        let
                                          val pIdx = (idx - r1) div 2
                                          val z = Vector.sub (rtsRaw, r1 + pIdx)
                                        in
                                          if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                                        end)
                                    fun embD x =
                                      let val embs = Nf.eltEmbed wpReq (kD, x) in
                                        Vector.tabulate (d, fn idx =>
                                          if idx < r1 then Vector.sub (embs, idx)
                                          else
                                            let
                                              val pIdx = (idx - r1) div 2
                                              val z = Vector.sub (embs, r1 + pIdx)
                                            in
                                              if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                                            end)
                                      end
                                    val bD = embD beta
                                    val fuD = Vector.map embD fuVec
                                    val entry = (wpReq, rtsD, bD, fuD)
                                  in
                                    dynCacheRef := SOME entry;
                                    entry
                                  end
                            (* Check a candidate exponent vector b = [b_0, ..., b_{r-1}] *)
                            fun testExps (bVec : IntInf.int vector) : unit =
                              let
                                val idx1 = 0
                                val idx2 = if d > 1 then 1 else 0
                                fun evalXYAt (wpUse, rtsUse, bEmbsUse, fuEmbsUse) =
                                  let
                                    fun computeEmb (eIdx : int) : ComplexBall.t =
                                      let
                                        val bE = Vector.sub (bEmbsUse, eIdx)
                                        fun mulU (kIdx, acc) =
                                          if kIdx >= r then acc
                                          else
                                            let val bk = Vector.sub (bVec, kIdx) in
                                              if bk = zeroI then mulU (kIdx + 1, acc)
                                              else
                                                let
                                                  val uE = Vector.sub (Vector.sub (fuEmbsUse, kIdx), eIdx)
                                                  val pU = ComplexBall.powInt wpUse (uE, bk)
                                                in
                                                  mulU (kIdx + 1, ComplexBall.mul wpUse (acc, pU))
                                                end
                                            end
                                      in
                                        mulU (0, bE)
                                      end
                                    val z1 = computeEmb idx1
                                    val z2 = computeEmb idx2
                                    val th1 = Vector.sub (rtsUse, idx1)
                                    val th2 = Vector.sub (rtsUse, idx2)
                                    val yBall = ComplexBall.divide wpUse
                                      (ComplexBall.sub wpUse (z1, z2), ComplexBall.sub wpUse (th2, th1))
                                    val xBall = ComplexBall.add wpUse (z1, ComplexBall.mul wpUse (th1, yBall))
                                  in
                                    (xBall, yBall)
                                  end
                                fun mayContainInt (rb : RealBall.t) : bool =
                                  case roundBallNearest rb of
                                    SOME n => RealBall.overlaps (rb, RealBall.fromIntInf n)
                                  | NONE => true
                                val (xBall0, yBall0) = evalXYAt (wp, allRoots, betaEmbs, fuEmbs)
                              in
                                if RealBall.containsZero (ComplexBall.im yBall0) andalso
                                   RealBall.containsZero (ComplexBall.im xBall0) then
                                  case (RealBall.roundInt (ComplexBall.re xBall0),
                                        RealBall.roundInt (ComplexBall.re yBall0)) of
                                    (SOME xv, SOME yv) => addMonicSol (xv, yv)
                                  | _ =>
                                      if mayContainInt (ComplexBall.re xBall0) andalso
                                         mayContainInt (ComplexBall.re yBall0) then
                                        let
                                          val maxB = Vector.foldl (fn (bk, m) => IntInf.max (m, IntInf.abs bk)) zeroI bVec
                                          val maxBInt = IntInf.toInt (IntInf.min (maxB, IntInf.fromInt 512))
                                          val wpNeed = Int.min (4096, Int.max (wp * 2, 256 + 8 * maxBInt))
                                          val (xBall1, yBall1) = evalXYAt (getDynData wpNeed)
                                        in
                                          if RealBall.containsZero (ComplexBall.im yBall1) andalso
                                             RealBall.containsZero (ComplexBall.im xBall1) then
                                            case (RealBall.roundInt (ComplexBall.re xBall1),
                                                  RealBall.roundInt (ComplexBall.re yBall1)) of
                                              (SOME xv, SOME yv) => addMonicSol (xv, yv)
                                            | _ => ()
                                          else ()
                                        end
                                      else ()
                                else ()
                              end
                            fun minLatDist (wpLoc : int, redBasis : IntMat.t, targetRaw : RealBall.t vector,
                                            cands : IntInf.int vector list) : RealBall.t =
                              let
                                val dim = IntMat.rows redBasis
                                fun distSq (zCol : IntInf.int vector) : RealBall.t =
                                  let
                                    fun sumR (i, acc) =
                                      if i >= dim then acc
                                      else
                                        let
                                          fun dot (j, s) =
                                            if j >= dim then s
                                            else dot (j + 1, IntInf.+ (s, IntInf.* (IntMat.sub (redBasis, i, j),
                                                                                    Vector.sub (zCol, j))))
                                          val diff = RealBall.sub wpLoc (RealBall.fromIntInf (dot (0, zeroI)),
                                                                         Vector.sub (targetRaw, i))
                                        in
                                          sumR (i + 1, RealBall.add wpLoc (acc, RealBall.sqr wpLoc diff))
                                        end
                                  in
                                    sumR (0, RealBall.zero)
                                  end
                                val dSqMin =
                                  case cands of
                                    [] => RealBall.zero
                                  | z0 :: rest =>
                                      List.foldl (fn (z, best) => RealBall.min wpLoc (best, distSq z))
                                        (distSq z0) rest
                                val dMin = RealBall.sqrt wpLoc dSqMin
                                (* LLL shortest-vector lower bound: lambda_1(L) >= ||b_1|| / 2^((dim-1)/2).
                                   By triangle inequality, at most one lattice point lies inside ball(lambda_1 / 2),
                                   and qfCvp (boundOpt = NONE) returns that closest point and tests it above. *)
                                val b1Sq =
                                  let
                                    fun go (i, acc) =
                                      if i >= dim then acc
                                      else go (i + 1, RealBall.add wpLoc (acc,
                                        RealBall.sqr wpLoc (RealBall.fromIntInf (IntMat.sub (redBasis, i, 0)))))
                                  in
                                    go (0, RealBall.zero)
                                  end
                                val lllFac = RealBall.sqrt wpLoc (RealBall.powInt wpLoc (RealBall.fromInt 2, IntInf.fromInt (dim - 1)))
                                val halfLam1 = RealBall.mul2Exp (RealBall.divide wpLoc (RealBall.sqrt wpLoc b1Sq, lllFac), IntInf.fromInt ~1)
                              in
                                RealBall.max wpLoc (dMin, halfLam1)
                              end
                            (* LLL reduction step reducing bBound using Bilu-Hanrot / Siegel forms *)
                            fun reduceBound (bCur : IntInf.int, iters : int) : IntInf.int =
                              if IntInf.<= (bCur, IntInf.fromInt 40) orelse iters >= 6 then bCur
                              else if r = 1 then
                                (* 1D complex cubic / 2-term inhomogeneous phase reduction *)
                                let
                                  val bitB = MathBits.bitLength bCur
                                  val pShift = 2 * bitB + 64
                                  val wpLoc = Int.max (wp, pShift + 64)
                                  val cScale = IntInf.<< (oneI, Word.fromInt pShift)
                                  val kLoc = if wpLoc <= wp then kWp else Nf.newPrec (k, wpLoc)
                                  val rtsLoc = Nf.roots kLoc
                                  val th1L = Vector.sub (rtsLoc, 0)
                                  val th2L = Vector.sub (rtsLoc, 1)
                                  val th3L = ComplexBall.conj th2L
                                  val bEmbsL = Nf.eltEmbed wpLoc (kLoc, beta)
                                  val uEmbsL = Nf.eltEmbed wpLoc (kLoc, Vector.sub (fuVec, 0))
                                  val b2 = Vector.sub (bEmbsL, 1)
                                  val b3 = ComplexBall.conj b2
                                  val u2 = Vector.sub (uEmbsL, 1)
                                  val u3 = ComplexBall.conj u2
                                  val alpha0 = ComplexBall.mul wpLoc
                                    (ComplexBall.divide wpLoc (ComplexBall.sub wpLoc (th3L, th1L),
                                                               ComplexBall.sub wpLoc (th1L, th2L)),
                                     ComplexBall.divide wpLoc (b2, b3))
                                  val alpha1 = ComplexBall.divide wpLoc (u2, u3)
                                  val twoPi = RealConst.tau wpLoc
                                  val phi0 = RealBall.divide wpLoc (ComplexBall.arg wpLoc alpha0, twoPi)
                                  val phi1 = RealBall.divide wpLoc (ComplexBall.arg wpLoc alpha1, twoPi)
                                  val cReal = RealBall.fromIntInf cScale
                                  val q1 = Option.getOpt (roundBallNearest (RealBall.mul wpLoc (cReal, phi1)), zeroI)
                                  val q0 = Option.getOpt (roundBallNearest (RealBall.mul wpLoc (cReal, phi0)), zeroI)
                                  val latMat = IntMat.fromRows (Vector.fromList [
                                    Vector.fromList [oneI, zeroI],
                                    Vector.fromList [q1, cScale]
                                  ])
                                  val uRed = lllCols {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100),
                                                      removeDeps = false} latMat
                                  val redBasis = IntMat.mul (latMat, uRed)
                                  val gram = IntMat.mul (IntMat.transpose redBasis, redBasis)
                                  val targetRaw = Vector.fromList [RealBall.zero, RealBall.fromIntInf (IntInf.~ q0)]
                                  val targetInRed =
                                    let
                                      val rbBall = BallLinAlg.realFromRows (Vector.tabulate (2, fn i =>
                                        Vector.tabulate (2, fn j => RealBall.fromIntInf (IntMat.sub (redBasis, i, j)))))
                                      val rhsT = BallLinAlg.realFromRows (Vector.tabulate (2, fn i =>
                                        Vector.fromList [Vector.sub (targetRaw, i)]))
                                    in
                                      case BallLinAlg.realSolve wpLoc (rbBall, rhsT) of
                                        SOME sMat => Vector.tabulate (2, fn i => BallLinAlg.realSub (sMat, i, 0))
                                      | NONE => Vector.fromList [RealBall.zero, RealBall.zero]
                                    end
                                  val cvp = Lattice.qfCvp wpLoc {
                                    gram = gram, target = targetInRed, boundOpt = NONE, maxVecsOpt = SOME 4
                                  }
                                  val () = List.app (fn zCol =>
                                    let
                                      val b1Cand = IntInf.+ (IntInf.* (IntMat.sub (uRed, 0, 0), Vector.sub (zCol, 0)),
                                                             IntInf.* (IntMat.sub (uRed, 0, 1), Vector.sub (zCol, 1)))
                                    in
                                      if IntInf.<= (IntInf.abs b1Cand, bCur) then testExps (Vector.fromList [b1Cand])
                                      else ()
                                    end) (#vectors cvp)
                                  val dMin = minLatDist (wpLoc, redBasis, targetRaw, #vectors cvp)
                                  val bCurReal = RealBall.fromIntInf bCur
                                  val errSlack = RealBall.add wpLoc (RealBall.mul wpLoc (RealBall.fromRational wpLoc
                                    (Rational.make (IntInf.fromInt 3, twoI)), bCurReal), RealBall.one)
                                  val gap = RealBall.sub wpLoc (dMin, errSlack)
                                  val bNew =
                                    if RealBall.provablyGt (gap, RealBall.zero) then
                                      let
                                        val epsMin = RealBall.divide wpLoc (gap, cReal)
                                        val epsVal = Real.max (1.0e~200, RealBall.toReal epsMin)
                                        val cPhase = Real.max (1.0, 2.0 * invANormInf * cSiegelReal)
                                        val lnYMax = (Math.ln cPhase - Math.ln epsVal) / Real.fromInt d
                                        val rawBNew = maxDelta * Real.max (1.0, lnYMax) + maxEta + 4.0
                                      in
                                        if Real.isFinite rawBNew andalso rawBNew < 1.0e9 then
                                          IntInf.fromInt (Int.max (30, Real.ceil rawBNew))
                                        else bCur
                                      end
                                    else bCur
                                in
                                  if IntInf.< (bNew, bCur) then reduceBound (bNew, iters + 1)
                                  else bCur
                                end
                              else
                                (* r >= 2: Bilu-Hanrot r x r inhomogeneous LLL reduction *)
                                let
                                  val bitB = MathBits.bitLength bCur
                                  val pShift = r * bitB + 64
                                  val wpLoc = Int.max (wp, pShift + 64)
                                  val cScale = IntInf.<< (oneI, Word.fromInt pShift)
                                  val cReal = RealBall.fromIntInf cScale
                                  (* Recompute delta, eta at wpLoc if wpLoc > wp *)
                                  val (dK0L, eK0L, dVecL, eVecL) =
                                    if wpLoc <= wp then (deltaK0, etaK0, deltaVec, etaVec)
                                    else
                                      let
                                        val kLoc = Nf.newPrec (k, wpLoc)
                                        val rtsLoc = Nf.roots kLoc
                                        val allRLoc = Vector.tabulate (d, fn idx =>
                                          if idx < r1 then Vector.sub (rtsLoc, idx)
                                          else
                                            let
                                              val pIdx = (idx - r1) div 2
                                              val z = Vector.sub (rtsLoc, r1 + pIdx)
                                            in
                                              if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                                            end)
                                        fun embL x =
                                          let val embs = Nf.eltEmbed wpLoc (kLoc, x) in
                                            Vector.tabulate (d, fn idx =>
                                              if idx < r1 then Vector.sub (embs, idx)
                                              else
                                                let
                                                  val pIdx = (idx - r1) div 2
                                                  val z = Vector.sub (embs, r1 + pIdx)
                                                in
                                                  if (idx - r1) mod 2 = 0 then z else ComplexBall.conj z
                                                end)
                                          end
                                        val fuEL = Vector.map embL fuVec
                                        val bEL = embL beta
                                        val thI0L = Vector.sub (allRLoc, i0)
                                        val matAL = BallLinAlg.realFromRows (Vector.tabulate (r, fn row =>
                                          let val rIdx = placeToRootIdx (Vector.sub (remVec, row)) in
                                            Vector.tabulate (r, fn col =>
                                              RealElem.ln wpLoc (ComplexBall.abs wpLoc
                                                (Vector.sub (Vector.sub (fuEL, col), rIdx))))
                                          end))
                                        val onesL = BallLinAlg.realFromRows (Vector.tabulate (r, fn _ =>
                                          Vector.fromList [RealBall.one]))
                                        val rhsBL = BallLinAlg.realFromRows (Vector.tabulate (r, fn row =>
                                          let
                                            val rIdx = placeToRootIdx (Vector.sub (remVec, row))
                                            val diffTh = ComplexBall.abs wpLoc
                                              (ComplexBall.sub wpLoc (Vector.sub (allRLoc, rIdx), thI0L))
                                            val absB = ComplexBall.abs wpLoc (Vector.sub (bEL, rIdx))
                                          in
                                            Vector.fromList [RealBall.sub wpLoc
                                              (RealElem.ln wpLoc diffTh, RealElem.ln wpLoc absB)]
                                          end))
                                      in
                                        case (BallLinAlg.realSolve wpLoc (matAL, onesL),
                                              BallLinAlg.realSolve wpLoc (matAL, rhsBL)) of
                                          (SOME dm, SOME em) =>
                                            let
                                              val dv = Vector.tabulate (r, fn i => BallLinAlg.realSub (dm, i, 0))
                                              val ev = Vector.tabulate (r, fn i => BallLinAlg.realSub (em, i, 0))
                                            in
                                              (Vector.sub (dv, k0), Vector.sub (ev, k0), dv, ev)
                                            end
                                        | _ => (deltaK0, etaK0, deltaVec, etaVec)
                                      end
                                  val latMat = IntMat.tabulate (r, r, fn (row, col) =>
                                    if row = k0 then
                                      if col = k0 then oneI else zeroI
                                    else if col = k0 then
                                      let
                                        val ratio = RealBall.divide wpLoc (Vector.sub (dVecL, row), dK0L)
                                      in
                                        IntInf.~ (Option.getOpt (roundBallNearest
                                          (RealBall.mul wpLoc (cReal, ratio)), zeroI))
                                      end
                                    else if col = row then cScale
                                    else zeroI)
                                  val target = Vector.tabulate (r, fn row =>
                                    if row = k0 then RealBall.zero
                                    else
                                      let
                                        val ratio = RealBall.divide wpLoc (Vector.sub (dVecL, row), dK0L)
                                        val shift = RealBall.sub wpLoc (Vector.sub (eVecL, row),
                                          RealBall.mul wpLoc (ratio, eK0L))
                                        val qShift = Option.getOpt (roundBallNearest
                                          (RealBall.mul wpLoc (cReal, shift)), zeroI)
                                      in
                                        RealBall.fromIntInf qShift
                                      end)
                                  val uRed = lllCols {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100),
                                                      removeDeps = false} latMat
                                  val redBasis = IntMat.mul (latMat, uRed)
                                  val gram = IntMat.mul (IntMat.transpose redBasis, redBasis)
                                  (* Find closest lattice vector to target in redBasis *)
                                  val targetInRed =
                                    let
                                      val rbBall = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
                                        Vector.tabulate (r, fn j => RealBall.fromIntInf (IntMat.sub (redBasis, i, j)))))
                                      val rhsT = BallLinAlg.realFromRows (Vector.tabulate (r, fn i =>
                                        Vector.fromList [Vector.sub (target, i)]))
                                    in
                                      case BallLinAlg.realSolve wpLoc (rbBall, rhsT) of
                                        SOME sMat => Vector.tabulate (r, fn i => BallLinAlg.realSub (sMat, i, 0))
                                      | NONE => Vector.tabulate (r, fn _ => RealBall.zero)
                                    end
                                  val cvp = Lattice.qfCvp wpLoc {
                                    gram = gram, target = targetInRed, boundOpt = NONE, maxVecsOpt = SOME 4
                                  }
                                  val () = List.app (fn zCol =>
                                    let
                                      val bCand = Vector.tabulate (r, fn i =>
                                        let
                                          fun dot (j, acc) =
                                            if j >= r then acc
                                            else dot (j + 1, IntInf.+ (acc,
                                              IntInf.* (IntMat.sub (uRed, i, j), Vector.sub (zCol, j))))
                                        in
                                          dot (0, zeroI)
                                        end)
                                    in
                                      if Vector.all (fn x => IntInf.<= (IntInf.abs x, bCur)) bCand then
                                        testExps bCand
                                      else ()
                                    end) (#vectors cvp)
                                  val dMin = minLatDist (wpLoc, redBasis, target, #vectors cvp)
                                  val bCurReal = RealBall.fromIntInf bCur
                                  val sqrtR = RealBall.sqrt wpLoc (RealBall.fromInt r)
                                  val errSlack = RealBall.mul wpLoc (sqrtR, RealBall.add wpLoc
                                    (bCurReal, RealBall.fromInt 2))
                                  val gap = RealBall.sub wpLoc (dMin, errSlack)
                                  val bNew =
                                    if RealBall.provablyGt (gap, RealBall.zero) then
                                      let
                                        val epsMin = RealBall.divide wpLoc (gap, cReal)
                                        val epsVal = Real.max (1.0e~200, RealBall.toReal epsMin)
                                        val cEff = Real.max (1.0, 2.0 * Math.sqrt (Real.fromInt (r - 1)) * invANormInf * cSiegelReal)
                                        val lnYMax = (Math.ln cEff - Math.ln epsVal) / Real.fromInt d
                                        val rawBNew = maxDelta * Real.max (1.0, lnYMax) + maxEta + 4.0
                                      in
                                        if Real.isFinite rawBNew andalso rawBNew < 1.0e9 then
                                          IntInf.fromInt (Int.max (30, Real.ceil rawBNew))
                                        else bCur
                                      end
                                    else bCur
                                in
                                  if IntInf.< (bNew, bCur) then reduceBound (bNew, iters + 1)
                                  else bCur
                                end
                            val bFinalInf = reduceBound (b0Init, 0)
                            val bFinal =
                              if IntInf.> (bFinalInf, IntInf.fromInt 100000) then
                                MathError.raiseError (MathError.Budget, "Thue.solve",
                                  "reduced Baker bound exceeds enumeration budget")
                              else IntInf.toInt bFinalInf
                            val yCapReal = Real.fromInt (IntInf.toInt yDirectCap + 1)
                            (* Final enumeration: for each b_{k0} in [-bFinal, bFinal], search dynamic box around approxKs *)
                            fun enumK0 (bk0 : int) : unit =
                              if bk0 > bFinal then ()
                              else
                                let
                                  val lnYEst = RealBall.divide wp
                                    (RealBall.sub wp (RealBall.fromInt bk0, etaK0), deltaK0)
                                  val lnYReal = RealBall.toReal lnYEst
                                  val yLow = Real.max (yCapReal,
                                    if Real.isFinite lnYReal andalso lnYReal > 3.0 then
                                      (if lnYReal > 500.0 then 1.0e200 else Math.exp (lnYReal - 1.5))
                                    else 1.0)
                                  val epsY = cSiegelReal / Math.pow (yLow, Real.fromInt d)
                                  val rawRad = 2.0 * invANormInf * epsY + 0.5
                                  val rad =
                                    if Real.isFinite rawRad andalso rawRad < 20.0 then
                                      Int.max (1, Real.ceil rawRad)
                                    else 20
                                  val approxKs = Vector.tabulate (r, fn k =>
                                    if k = k0 then IntInf.fromInt bk0
                                    else
                                      let
                                        val est = RealBall.add wp
                                          (RealBall.mul wp (Vector.sub (deltaVec, k), lnYEst),
                                           Vector.sub (etaVec, k))
                                      in
                                        Option.getOpt (roundBallNearest est, zeroI)
                                      end)
                                  fun enumRest (idx : int, cur : IntInf.int list) : unit =
                                    if idx >= r then testExps (Vector.fromList (List.rev cur))
                                    else if idx = k0 then enumRest (idx + 1, IntInf.fromInt bk0 :: cur)
                                    else
                                      let
                                        val center = Vector.sub (approxKs, idx)
                                        fun loopOff dOff =
                                          if dOff > rad then ()
                                          else (enumRest (idx + 1, IntInf.+ (center, IntInf.fromInt dOff) :: cur);
                                                loopOff (dOff + 1))
                                      in
                                        loopOff (~rad)
                                      end
                                in
                                  enumRest (0, []);
                                  enumK0 (bk0 + 1)
                                end
                          in
                            enumK0 (~bFinal)
                          end
                      | _ => ()
                    end
                  val () = List.app (fn beta =>
                    let
                      fun loopI0 i0 =
                        if i0 >= r1 then ()
                        else (solveBetaRoot (beta, i0); loopI0 (i0 + 1))
                    in
                      loopI0 0
                    end) betaList
                in
                  sortDedupPairs (!solsRef)
                end
            end
        end
    end

  and solve (th : t, rhs : IntInf.int, facOpt : FactorInt.factorization option)
        : (IntInf.int * IntInf.int) list =
    case #kind th of
      LinearKind poly =>
        if rhs = zeroI then
          MathError.raiseError (MathError.Domain, "Thue.solve",
            "linear form has infinitely many solutions")
        else
          let
            val a = IntPoly.coeff (poly, 1)
            val b = IntPoly.coeff (poly, 0)
            val g = FactorInt.gcd (a, b)
          in
            if IntInf.rem (rhs, g) <> zeroI then []
            else
              MathError.raiseError (MathError.Domain, "Thue.solve",
                "linear form has infinitely many solutions")
          end
    | QuadraticNegKind poly => solveQuadraticNeg (poly, rhs, facOpt)
    | QuadraticPosKind _ =>
        MathError.raiseError (MathError.Domain, "Thue.solve",
          "indefinite quadratic form may have infinitely many solutions")
    | ReducibleKind {origPoly, content, factors, unconditional} =>
        solveReducible (origPoly, content, factors, unconditional, rhs, facOpt)
    | IrreducibleKind {origPoly, monicPoly, lead, bnf, r1, r2, roots, sepDelta, minIm} =>
        solveIrreducible (origPoly, monicPoly, lead, bnf, r1, r2, roots, sepDelta, minIm, rhs, facOpt)
end
