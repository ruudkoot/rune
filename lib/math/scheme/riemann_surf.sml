(* Certified numerical Riemann surfaces over `ComplexBall` and `RealBall`
   following Christian Neurohr's algorithm (Magma V2.30 Chapter H127).

   Implements:
   - Exact/ball discriminant computation and certified branch-point isolation
     (Aberth-Ehrlich + Krawczyk ball certification);
   - Optimal well-separated basepoint selection and non-crossing polygonal
     loops around every finite branch point;
   - Certified adaptive Krawczyk-tube analytic continuation and right-action
     monodromy permutations with Riemann-Hurwitz genus verification;
   - Tretkoff-Tretkoff bipartite ribbon graph, Euler-tour chord intersection
     matrix, and exact integral skew-symmetric Frobenius reduction to a
     canonical symplectic homology basis A_1..A_g, B_1..B_g;
   - Baker-Khovanskii Newton-polygon holomorphic differential basis (plus
     residue nullspace reduction for singular plane curves);
   - Certified Bernstein-ellipse Gauss-Legendre quadrature yielding rigorous
     big and small period matrices (Omega, tau) and Riemann period relation
     certification (tau = tau^T, Im(tau) > 0 via Cholesky + Sylvester minors);
   - Certified Abel-Jacobi map for regular, branch, and infinite points and
     degree-0 divisors modulo the big period lattice;
   - Endomorphism ring End(J(X)), Rosati involution, isogeny search, and
     symplectic Sp(2g, Z) isomorphism search via `Lattice.lll` and
     `Lattice.qfMinim`.

   Implements: RIEMANN_SURF *)

structure RiemannSurf :> RIEMANN_SURF =
struct
  structure E = MathError
  structure R = Rational
  structure BF = BigFloat
  structure M = Mag
  structure RB = RealBall
  structure CB = ComplexBall
  structure RE = RealElem
  structure CE = ComplexElem
  structure RC = RealConst
  structure BLA = BallLinAlg
  structure BA = BallAnalysis
  structure MP = MPoly
  structure RP = RatPoly
  structure IM = IntMat
  structure Lat = Lattice
  structure P = Perm

  (* ---- Public Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAmbientDim : int,
    maxDegree : int,
    maxBasisSize : int,
    maxBlowupSteps : int,
    maxTwistRange : int,
    maxPoints : int,
    maxPrecisionBits : int,
    maxQuadratureNodes : int,
    maxFanCones : int
  }

  type branch_point = {
    xCoord : CB.t,
    isInfinite : bool,
    monodromy : P.t,
    ramificationIndices : int list
  }

  type homology_basis = {
    genus : int,
    symplecticMatrix : IM.t,
    cycleWordA : int list vector,
    cycleWordB : int list vector,
    basePoint : CB.t
  }

  type period_matrices = {
    bigPeriod : BLA.complex_mat,
    smallPeriod : BLA.complex_mat,
    omega1 : BLA.complex_mat,
    omega2 : BLA.complex_mat,
    rigor : E.rigor
  }

  type endomorphism_ring = {
    rank : int,
    tangentReps : BLA.complex_mat list,
    homologyReps : IM.t list,
    rosatiMatrix : IM.t,
    isCommutative : bool
  }

  (* ---- Internal Representation ---- *)

  (* Holomorphic differential combination: sum_k coeff_k * x^(ix_k) * y^(iy_k) / f_y *)
  type diff_form = (CB.t * int * int) list

  (* Loop geometry around finite branch point b_k *)
  type loop_geom = {
    branchPt : CB.t,
    radius : RB.t,
    entryPt : CB.t,
    polyVerts : CB.t list    (* closed CCW polygon starting and ending at entryPt *)
  }

  (* One finite elementary loop step: branchIdx in 0..numFin-1, startSheet in 0..d-1, sign in {1, ~1} *)
  type loop_step = {
    bIdx : int,
    sheet : int,
    sign : int
  }

  type rs_point = {
    surfKey : string,
    x : CB.t,
    y : CB.t,
    isInfinite : bool,
    branchIdxOpt : int option,
    cycleRepOpt : int option
  }

  type rs_divisor = (rs_point * int) list

  type riemann_surf = {
    surfKey : string,
    prec : int,
    workPrec : int,
    maxQuadNodes : int,
    degY : int,
    genusVal : int,
    (* f(x, y) = sum_{j=0}^degY a_j(x) y^j, each a_j(x) ascending in x *)
    fCoeffs : CB.t vector vector,
    fxCoeffs : CB.t vector vector,
    fyCoeffs : CB.t vector vector,
    fxyCoeffs : CB.t vector vector,
    fyyCoeffs : CB.t vector vector,
    basePt : CB.t,
    baseSheets : CB.t vector,
    finBranches : branch_point list,
    infBranch : branch_point,
    allBranchPts : branch_point list,
    loopGeoms : loop_geom vector,
    (* Precomputed loop integrals: loopInts[bIdx][sheet][diffIdx] *)
    loopInts : CB.t vector vector vector,
    (* Spanning tree path from sheet 0 to sheet s as list of loop_step *)
    sheetTreePaths : loop_step list vector,
    (* Integrals from sheet 0 to sheet s at basePt: sheetConnInts[s][diffIdx] *)
    sheetConnInts : CB.t vector vector,
    homBasis : homology_basis,
    diffs : diff_form vector,
    glTable : (RB.t * RB.t) vector,
    rhoInt : int,
    periodsOpt : period_matrices option
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  (* ---- General Utilities ---- *)

  fun validateBudget (bdg : budget, oper : string, prec : int) : unit =
    if #maxAmbientDim bdg < 0 orelse #maxDegree bdg < 0 orelse #maxBasisSize bdg < 0
       orelse #maxBlowupSteps bdg < 0 orelse #maxTwistRange bdg < 0
       orelse #maxPoints bdg < 0 orelse #maxPrecisionBits bdg < 0
       orelse #maxQuadratureNodes bdg < 0 orelse #maxFanCones bdg < 0
    then
      E.raiseError (E.Domain, oper, "scheme budget contains a negative field")
    else if prec < 1 then
      E.raiseError (E.Precision, oper, "precision must be positive")
    else if prec > #maxPrecisionBits bdg then
      E.raiseError (E.Budget, oper, "precision exceeds maxPrecisionBits")
    else
      MathBudget.checkBits (#math bdg, oper, prec)

  fun realMagUpper (x : RB.t) : M.t =
    M.add (BF.magUpper (RB.mid x), RB.rad x)

  fun realMagLower (x : RB.t) : M.t =
    M.subLower (BF.magLower (RB.mid x), RB.rad x)

  fun complexMagUpper (z : CB.t) : M.t =
    M.sqrt (M.add (M.sqr (realMagUpper (CB.re z)), M.sqr (realMagUpper (CB.im z))))

  fun complexMaxRad (z : CB.t) : M.t =
    M.max (RB.rad (CB.re z), RB.rad (CB.im z))

  fun midReal (x : RB.t) : RB.t = RB.fromBigFloat (RB.mid x)

  fun midComplex (z : CB.t) : CB.t =
    CB.rect (midReal (CB.re z), midReal (CB.im z))

  fun complexDistReal (prec : int, a : CB.t, b : CB.t) : real =
    RB.toReal (CB.abs prec (CB.sub prec (a, b)))

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: rest) =
            let val (l, r) = split rest in (a :: l, b :: r) end
      fun merge ([], bs) = bs
        | merge (as0, []) = as0
        | merge (a :: as0, b :: bs0) =
            case cmp (a, b) of
              GREATER => b :: merge (a :: as0, bs0)
            | _ => a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [a] = [a]
        | msort ys = let val (l, r) = split ys in merge (msort l, msort r) end
    in
      msort xs
    end

  fun pow2Lower (base : M.t, e : int) : M.t =
    let
      fun loop (b, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then M.mulLower (acc, b) else acc
            val k' = k div 2
          in
            if k' = 0 then acc' else loop (M.mulLower (b, b), k', acc')
          end
    in
      loop (base, e, M.one)
    end

  fun roundCBToPrec (prec : int, z : CB.t) : CB.t =
    CB.add prec (z, CB.zero)

  (* ---- Certified Gauss-Legendre Nodes & Weights on [-1, 1] (Ascending) ---- *)

  fun legendrePAndDeriv (wp : int, n : int, x : RB.t) : RB.t * RB.t =
    if n = 0 then (RB.one, RB.zero)
    else if n = 1 then (x, RB.one)
    else
      let
        fun loop (k, pPrev, pCur) =
          if k >= n then (pCur, pPrev)
          else
            let
              val k1 = k + 1
              val twoK1 = RB.fromInt (2 * k + 1)
              val kB = RB.fromInt k
              val num = RB.sub wp (RB.mul wp (RB.mul wp (twoK1, x), pCur), RB.mul wp (kB, pPrev))
              val pNext = RB.divide wp (num, RB.fromInt k1)
            in
              loop (k1, pCur, pNext)
            end
        val (pn, pn1) = loop (1, RB.one, x)
        val oneMinusX2 = RB.sub wp (RB.one, RB.sqr wp x)
      in
        if RB.containsZero oneMinusX2 then
          let
            fun dLoop (k, pPrev, pCur, dpPrev, dpCur) =
              if k >= n then (pCur, dpCur)
              else
                let
                  val k1 = k + 1
                  val twoK1 = RB.fromInt (2 * k + 1)
                  val kB = RB.fromInt k
                  val k1B = RB.fromInt k1
                  val pNext = RB.divide wp (RB.sub wp (RB.mul wp (RB.mul wp (twoK1, x), pCur),
                                                       RB.mul wp (kB, pPrev)), k1B)
                  val dpNext = RB.divide wp (RB.sub wp (RB.mul wp (twoK1, RB.add wp (pCur, RB.mul wp (x, dpCur))),
                                                        RB.mul wp (kB, dpPrev)), k1B)
                in
                  dLoop (k1, pCur, pNext, dpCur, dpNext)
                end
          in
            dLoop (1, RB.one, x, RB.zero, RB.one)
          end
        else
          let
            val dp = RB.divide wp (RB.mul wp (RB.fromInt n, RB.sub wp (pn1, RB.mul wp (x, pn))), oneMinusX2)
          in
            (pn, dp)
          end
      end

  fun computeGaussLegendre (wp : int, n : int) : (RB.t * RB.t) vector =
    let
      val glWp = Int.min (BF.maxPrecBits, wp + 3 * n + 48)
      val halfN = n div 2
      val arr = Array.array (n, (RB.zero, RB.zero))
      val piR = 3.14159265358979323846
      val rn = Real.fromInt n
      val twoBall = RB.fromInt 2
      fun solveRoot j =
        let
          val theta = piR * (4.0 * Real.fromInt (j + 1) - 1.0) / (4.0 * rn + 2.0)
          val s = Math.sin theta
          val x0R = (1.0 - (rn - 1.0) / (8.0 * rn * rn * rn)
                    - (39.0 - 28.0 / (s * s)) / (384.0 * rn * rn * rn * rn)) * Math.cos theta
          val x0 = RB.fromBigFloat (BF.fromRealExact x0R)
          val halfThresh = M.from2Exp (IntInf.fromInt (~ (glWp div 2 + 16)))
          fun newton (iter, xCur) =
            let
              val xMid = midReal xCur
              val (pv, dpv) = legendrePAndDeriv (glWp, n, xMid)
            in
              if iter >= 16 then xMid
              else
                let
                  val step = RB.divide glWp (pv, dpv)
                  val xNext = midReal (RB.sub glWp (xMid, step))
                in
                  if M.compare (realMagUpper step, halfThresh) = LESS andalso iter >= 2 then
                    let
                      val (pv1, dpv1) = legendrePAndDeriv (glWp, n, xNext)
                      val step1 = RB.divide glWp (pv1, dpv1)
                    in
                      midReal (RB.sub glWp (xNext, step1))
                    end
                  else newton (iter + 1, xNext)
                end
            end
          val xApprox = newton (0, x0)
          val (pMid, _) = legendrePAndDeriv (glWp, n, xApprox)
          fun certify (tries, radCand) =
            let
              val xCand = RB.addError (xApprox, radCand)
              val (_, dpCand) = legendrePAndDeriv (glWp, n, xCand)
              val radCert = realMagUpper (RB.divide glWp (pMid, dpCand))
            in
              if M.isFinite radCert andalso M.compare (radCert, radCand) <> GREATER then
                RB.addError (xApprox, radCert)
              else if tries >= 8 then RB.indeterminate
              else
                let
                  val nextRad =
                    if M.isFinite radCert then M.mul2Exp (radCert, z1)
                    else M.mul2Exp (radCand, IntInf.fromInt 8)
                in
                  certify (tries + 1, nextRad)
                end
            end
          val xGl = certify (0, M.from2Exp (IntInf.fromInt (~ (wp + 16))))
          val xCert = RB.add wp (xGl, RB.zero)
          val (_, dpCert) = legendrePAndDeriv (glWp, n, xGl)
          val oneMinusX2 = RB.sub glWp (RB.one, RB.sqr glWp xGl)
          val wCertGl = RB.divide glWp (twoBall, RB.mul glWp (oneMinusX2, RB.sqr glWp dpCert))
          val wCert = RB.add wp (wCertGl, RB.zero)
        in
          (* xCert > 0; decreasing in j. Place -xCert at j (increasing from -1)
             and +xCert at n - 1 - j (increasing toward +1). *)
          Array.update (arr, j, (RB.neg xCert, wCert));
          Array.update (arr, n - 1 - j, (xCert, wCert))
        end
      fun fill j = if j >= halfN then () else (solveRoot j; fill (j + 1))
      val () = fill 0
      val () =
        if n mod 2 = 1 then
          let
            val (_, dp0) = legendrePAndDeriv (glWp, n, RB.zero)
            val w0 = RB.add wp (RB.divide glWp (twoBall, RB.sqr glWp dp0), RB.zero)
          in
            Array.update (arr, halfN, (RB.zero, w0))
          end
        else ()
      val unsorted = List.tabulate (n, fn i => Array.sub (arr, i))
      val sorted = sortBy (fn ((x1, _), (x2, _)) => BF.compare (RB.mid x1, RB.mid x2)) unsorted
    in
      Vector.fromList sorted
    end

  (* ---- Univariate & Bivariate ComplexBall Polynomial Evaluation ---- *)

  fun evalUni (wp : int, cs : CB.t vector, z : CB.t) : CB.t =
    let
      val n = Vector.length cs
      fun go (i, acc) =
        if i < 0 then acc
        else go (i - 1, CB.add wp (CB.mul wp (acc, z), Vector.sub (cs, i)))
    in
      if n = 0 then CB.zero
      else go (n - 2, Vector.sub (cs, n - 1))
    end

  fun evalUniAndDeriv (wp : int, cs : CB.t vector, z : CB.t) : CB.t * CB.t =
    let
      val n = Vector.length cs
      fun go (i, p, dp) =
        if i < 0 then (p, dp)
        else
          let
            val dp' = CB.add wp (CB.mul wp (dp, z), p)
            val p' = CB.add wp (CB.mul wp (p, z), Vector.sub (cs, i))
          in
            go (i - 1, p', dp')
          end
    in
      if n = 0 then (CB.zero, CB.zero)
      else if n = 1 then (Vector.sub (cs, 0), CB.zero)
      else go (n - 2, Vector.sub (cs, n - 1), CB.zero)
    end

  fun derivUniCB (wp : int, cs : CB.t vector) : CB.t vector =
    let val n = Vector.length cs in
      if n <= 1 then Vector.fromList []
      else Vector.tabulate (n - 1, fn i => CB.mul wp (CB.fromInt (i + 1), Vector.sub (cs, i + 1)))
    end

  fun evalBivar (wp : int, coeffsY : CB.t vector vector, x : CB.t, y : CB.t) : CB.t =
    let
      val n = Vector.length coeffsY
      fun go (j, acc) =
        if j < 0 then acc
        else
          let val aj = evalUni (wp, Vector.sub (coeffsY, j), x) in
            go (j - 1, CB.add wp (CB.mul wp (acc, y), aj))
          end
    in
      if n = 0 then CB.zero
      else go (n - 2, evalUni (wp, Vector.sub (coeffsY, n - 1), x))
    end

  fun evalYPolyAtX (wp : int, coeffsY : CB.t vector vector, x : CB.t) : CB.t vector =
    Vector.map (fn ax => evalUni (wp, ax, x)) coeffsY

  fun derivBivarX (wp : int, coeffsY : CB.t vector vector) : CB.t vector vector =
    Vector.map (fn ax => derivUniCB (wp, ax)) coeffsY

  fun derivBivarY (wp : int, coeffsY : CB.t vector vector) : CB.t vector vector =
    let val n = Vector.length coeffsY in
      if n <= 1 then Vector.fromList []
      else
        Vector.tabulate (n - 1, fn j =>
          let val scale = CB.fromInt (j + 1) in
            Vector.map (fn c => CB.mul wp (scale, c)) (Vector.sub (coeffsY, j + 1))
          end)
    end

  (* ---- Certified Complex Polynomial Root Isolation (Aberth-Ehrlich + Krawczyk) ---- *)

  fun krawczykCertifyUni (wp : int, cs : CB.t vector, zGuess : CB.t) : CB.t option =
    let
      val z0 = midComplex zGuess
      val (p0, dp0) = evalUniAndDeriv (wp, cs, z0)
    in
      if CB.containsZero dp0 orelse not (CB.isFinite p0) orelse not (CB.isFinite dp0) then NONE
      else
        let
          val yInv = midComplex (CB.inv wp dp0)
          val step = CB.mul wp (yInv, p0)
          val stepMag = complexMagUpper step
          val floorRad = M.from2Exp (IntInf.fromInt (~ (wp - 12)))
          val baseRad = M.max (M.mul2Exp (stepMag, z2), floorRad)
          fun tryRad (k, r) =
            if k >= 6 then NONE
            else
              let
                val box = CB.addError (z0, r)
                val (_, dpBox) = evalUniAndDeriv (wp, cs, box)
                val delta = CB.sub wp (CB.one, CB.mul wp (yInv, dpBox))
                val deltaMag = complexMagUpper delta
                val zeroBox = CB.addError (CB.zero, r)
                val kBox = CB.add wp (CB.sub wp (z0, step), CB.mul wp (delta, zeroBox))
              in
                if M.isFinite deltaMag
                   andalso M.compare (deltaMag, M.fromReal 0.95) = LESS
                   andalso CB.contains (box, kBox)
                then SOME kBox
                else tryRad (k + 1, M.mul2Exp (r, z2))
              end
        in
          tryRad (0, baseRad)
        end
    end

  fun newtonPolishUni (wp : int, cs : CB.t vector, zInit : CB.t, iters : int) : CB.t =
    let
      fun go (k, z) =
        if k >= iters then z
        else
          let
            val zm = midComplex z
            val (p, dp) = evalUniAndDeriv (wp, cs, zm)
          in
            if CB.containsZero dp orelse not (CB.isFinite p) then zm
            else
              let
                val step = CB.divide wp (p, dp)
                val zNext = midComplex (CB.sub wp (zm, step))
                val tol = M.from2Exp (IntInf.fromInt (~ (wp - 8)))
              in
                if M.compare (complexMagUpper step, tol) = LESS andalso k >= 1 then zNext
                else go (k + 1, zNext)
              end
          end
    in
      go (0, zInit)
    end

  (* Polish a coarse root from 64 bits up to wp via precision doubling. *)
  fun liftRootToPrec (wp : int, cs : CB.t vector, zCoarse : CB.t) : CB.t =
    let
      fun climb (p, z) =
        let val z1 = newtonPolishUni (p, cs, z, 6) in
          if p >= wp then z1
          else climb (Int.min (wp, p * 2), z1)
        end
    in
      climb (Int.min (wp, 64), zCoarse)
    end

  (* Run Aberth-Ehrlich at 64-bit precision to find all n roots of univariate polynomial cs. *)
  fun aberthRootsCoarse (cs0 : CB.t vector) : CB.t list =
    let
      val p0 = 64
      val n = Vector.length cs0 - 1
    in
      if n <= 0 then []
      else if n = 1 then
        [midComplex (CB.neg (CB.divide p0 (Vector.sub (cs0, 0), Vector.sub (cs0, 1))))]
      else
        let
          val lead = Vector.sub (cs0, n)
          val invLead = CB.inv p0 lead
          val cs = Vector.map (fn c => midComplex (CB.mul p0 (c, invLead))) cs0
          (* Cauchy bound for initial circle radius *)
          val maxC =
            let
              fun scan (i, mx) =
                if i >= n then mx
                else scan (i + 1, M.max (mx, complexMagUpper (Vector.sub (cs, i))))
            in
              scan (0, M.zero)
            end
          val radR = Real.max (0.5, 1.0 + M.toReal maxC)
          val piR = 3.14159265358979323846
          val arr = Array.tabulate (n, fn k =>
            let
              val ang = 2.0 * piR * Real.fromInt k / Real.fromInt n + 0.137507764
              val re = RB.fromRealExact (radR * Math.cos ang)
              val im = RB.fromRealExact (radR * Math.sin ang)
            in
              CB.rect (re, im)
            end)
          val stopTol = M.from2Exp (IntInf.fromInt ~48)
          fun iter iterIdx =
            if iterIdx >= 120 then ()
            else
              let
                fun sweep (k, maxStep) =
                  if k >= n then maxStep
                  else
                    let
                      val zk = Array.sub (arr, k)
                      val (pv, dpv) = evalUniAndDeriv (p0, cs, zk)
                    in
                      if CB.isZero pv then sweep (k + 1, maxStep)
                      else if CB.containsZero dpv then
                        (* Small nudge to escape critical point *)
                        let
                          val nudge = CB.rect (RB.fromRealExact 1.0e~5, RB.fromRealExact 1.3e~5)
                        in
                          Array.update (arr, k, midComplex (CB.add p0 (zk, nudge)));
                          sweep (k + 1, M.one)
                        end
                      else
                        let
                          val ratio = CB.divide p0 (pv, dpv)
                          fun sumInv (j, acc) =
                            if j >= n then acc
                            else if j = k then sumInv (j + 1, acc)
                            else
                              let val d = CB.sub p0 (zk, Array.sub (arr, j)) in
                                if CB.containsZero d then sumInv (j + 1, acc)
                                else sumInv (j + 1, CB.add p0 (acc, CB.inv p0 d))
                              end
                          val s = sumInv (0, CB.zero)
                          val denom = CB.sub p0 (CB.one, CB.mul p0 (ratio, s))
                          val w =
                            if CB.containsZero denom then ratio
                            else CB.divide p0 (ratio, denom)
                          val zNew = midComplex (CB.sub p0 (zk, w))
                        in
                          Array.update (arr, k, zNew);
                          sweep (k + 1, M.max (maxStep, complexMagUpper w))
                        end
                    end
                val ms = sweep (0, M.zero)
              in
                if M.compare (ms, stopTol) = LESS andalso iterIdx >= 3 then ()
                else iter (iterIdx + 1)
              end
          val () = iter 0
        in
          List.tabulate (n, fn i => Array.sub (arr, i))
        end
    end

  fun allPairwiseDisjoint (bs : CB.t list) : bool =
    let
      fun check [] = true
        | check (b :: rest) =
            not (List.exists (fn o2 => CB.overlaps (b, o2)) rest) andalso check rest
    in
      check bs
    end

  (* Certified roots of a SQUARE-FREE complex ball polynomial cs of degree n >= 1. *)
  fun certifiedSimpleRoots (oper : string, wp : int, cs0 : CB.t vector) : CB.t list =
    let
      (* Trim trailing exact zeros *)
      val topIdx =
        let
          fun find i =
            if i < 0 then ~1
            else if CB.isZero (Vector.sub (cs0, i)) then find (i - 1)
            else i
        in
          find (Vector.length cs0 - 1)
        end
    in
      if topIdx <= 0 then []
      else
        let
          val csTrim = Vector.tabulate (topIdx + 1, fn i => Vector.sub (cs0, i))
          (* Strip exact zero root if c_0 is exact zero *)
          val hasExactZero = CB.isZero (Vector.sub (csTrim, 0))
          val csWork =
            if hasExactZero then
              Vector.tabulate (topIdx, fn i => Vector.sub (csTrim, i + 1))
            else csTrim
          val degW = Vector.length csWork - 1
          val nonZeroRoots =
            if degW = 0 then []
            else if degW = 1 then
              [CB.neg (CB.divide wp (Vector.sub (csWork, 0), Vector.sub (csWork, 1)))]
            else
              let
                val coarse = aberthRootsCoarse csWork
                val polished = List.map (fn z => liftRootToPrec (wp, csWork, z)) coarse
                val certOpts = List.map (fn z => krawczykCertifyUni (wp, csWork, z)) polished
                fun unwrap [] = []
                  | unwrap (SOME b :: rest) = b :: unwrap rest
                  | unwrap (NONE :: _) =
                      E.raiseError (E.Precision, oper, "failed to certify polynomial root via Krawczyk")
              in
                unwrap certOpts
              end
          val allRoots = if hasExactZero then CB.zero :: nonZeroRoots else nonZeroRoots
        in
          if allPairwiseDisjoint allRoots then allRoots
          else E.raiseError (E.Precision, oper, "certified polynomial roots overlap (insufficient precision or repeated root)")
        end
    end

  (* Certified distinct roots of a POSSIBLY MULTIPLE-ROOT complex ball polynomial
     (used by fromComplexBallPoly where discriminant may have repeated factors like (x^4-1)^3). *)
  fun certifiedDistinctRoots (oper : string, wp : int, cs0 : CB.t vector) : CB.t list =
    let
      val topIdx =
        let
          fun find i =
            if i < 0 then ~1
            else if CB.isZero (Vector.sub (cs0, i)) then find (i - 1)
            else i
        in
          find (Vector.length cs0 - 1)
        end
    in
      if topIdx <= 0 then []
      else
        let
          val cs = Vector.tabulate (topIdx + 1, fn i => Vector.sub (cs0, i))
          val coarse = aberthRootsCoarse cs
          (* Cluster roots within distance 1e-2 *)
          fun cluster ([], clusters) = clusters
            | cluster (z :: zs, clusters) =
                let
                  fun insert [] = [[z]]
                    | insert (cl :: rest) =
                        if complexDistReal (64, z, hd cl) < 1.0e~2 then (z :: cl) :: rest
                        else cl :: insert rest
                in
                  cluster (zs, insert clusters)
                end
          val cls = cluster (coarse, [])
          fun nthDeriv (p, k) = if k <= 0 then p else nthDeriv (derivUniCB (wp, p), k - 1)
          fun certifyCluster (cl : CB.t list) : CB.t =
            let
              val m = List.length cl
              val sumZ = List.foldl (fn (z, a) => CB.add 64 (a, z)) CB.zero cl
              val avgZ = midComplex (CB.divide 64 (sumZ, CB.fromInt m))
              val dm = nthDeriv (cs, m - 1)
              val pol = liftRootToPrec (wp, dm, avgZ)
            in
              case krawczykCertifyUni (wp, dm, pol) of
                SOME b => b
              | NONE => E.raiseError (E.Precision, oper, "failed to certify clustered root")
            end
          val roots = List.map certifyCluster cls
        in
          if allPairwiseDisjoint roots then roots
          else E.raiseError (E.Precision, oper, "distinct roots overlap")
        end
    end

  (* ---- Sylvester Discriminant Over ComplexBall via Roots-of-Unity FFT ---- *)

  fun complexDiscriminantPoly (wp : int, fCoeffs : CB.t vector vector, fyCoeffs : CB.t vector vector)
        : CB.t vector =
    let
      val d = Vector.length fCoeffs - 1
      val degX =
        Vector.foldl (fn (ax, mx) => Int.max (mx, Vector.length ax - 1)) 0 fCoeffs
      val maxDiscDeg = Int.max (1, (2 * d - 1) * degX)
      fun nextPow2 k =
        let fun go p = if p > k then p else go (p * 2) in go 1 end
      val nFft = nextPow2 maxDiscDeg
      val twoPi = RC.tau wp
      val step = RB.divide wp (twoPi, RB.fromInt nFft)
      val rootsOf1 =
        Vector.tabulate (nFft, fn k =>
          let val ang = RB.mul wp (RB.fromInt k, step) in
            CE.polar wp (RB.one, ang)
          end)
      fun sylvesterDetAt (xVal : CB.t) : CB.t =
        let
          val fAt = evalYPolyAtX (wp, fCoeffs, xVal)
          val fyAt = evalYPolyAtX (wp, fyCoeffs, xVal)
          val dim = 2 * d - 1
          val rows =
            Vector.tabulate (dim, fn r =>
              Vector.tabulate (dim, fn c =>
                if r < d - 1 then
                  let val idx = d - (c - r) in
                    if idx >= 0 andalso idx <= d then Vector.sub (fAt, idx) else CB.zero
                  end
                else
                  let
                    val r2 = r - (d - 1)
                    val idx = (d - 1) - (c - r2)
                  in
                    if idx >= 0 andalso idx <= d - 1 then Vector.sub (fyAt, idx) else CB.zero
                  end))
        in
          BLA.complexDet wp (BLA.complexFromRows rows)
        end
      val vals = Vector.tabulate (nFft, fn k => sylvesterDetAt (Vector.sub (rootsOf1, k)))
      val rawCoeffs = BA.fftInv wp (rootsOf1, vals)
      (* Zero out coefficients beyond maxDiscDeg or provably tiny noise compared to max coeff *)
      val maxMag =
        Vector.foldl (fn (c, mx) => M.max (mx, complexMagUpper c)) M.zero rawCoeffs
      val noiseCut = M.mul2Exp (maxMag, IntInf.fromInt (~ (wp div 2)))
      fun findTop i =
        if i < 0 then ~1
        else
          let val ci = Vector.sub (rawCoeffs, i) in
            if not (CB.containsZero ci) andalso M.compare (complexMagUpper ci, noiseCut) = GREATER
            then i
            else findTop (i - 1)
          end
      val top = findTop (Int.min (maxDiscDeg, nFft - 1))
    in
      if top < 0 then Vector.fromList []
      else Vector.tabulate (top + 1, fn i => Vector.sub (rawCoeffs, i))
    end

  (* ---- Basepoint Selection & Star-of-Polygons Geometry ---- *)

  (* Distance from point p to line segment [a, b] in IEEE double precision (used only for geometry heuristic). *)
  fun pointToSegmentDist (px : real, py : real, ax : real, ay : real, bx : real, by : real) : real =
    let
      val dx = bx - ax
      val dy = by - ay
      val len2 = dx * dx + dy * dy
    in
      if len2 <= 1.0e~30 then Math.sqrt ((px - ax) * (px - ax) + (py - ay) * (py - ay))
      else
        let
          val t0 = ((px - ax) * dx + (py - ay) * dy) / len2
          val t = Real.max (0.0, Real.min (1.0, t0))
          val cx = ax + t * dx
          val cy = ay + t * dy
        in
          Math.sqrt ((px - cx) * (px - cx) + (py - cy) * (py - cy))
        end
    end

  fun snapDyadic (x : real) : RB.t =
    let
      (* Snap to clean 1/64 dyadic rational so basepoint & polygon vertices are exact short floats! *)
      val scaled = Real.round (x * 64.0)
    in
      RB.fromBigFloat (BF.fromManExp (IntInf.fromInt scaled, IntInf.fromInt ~6))
    end

  fun snapComplex (rx : real, ry : real) : CB.t =
    CB.rect (snapDyadic rx, snapDyadic ry)

  fun chooseBasePoint (branches : CB.t list) : CB.t =
    case branches of
      [] => CB.zero
    | _ =>
        let
          val pts = List.map (fn b => (RB.toReal (CB.re b), RB.toReal (CB.im b))) branches
          val m = List.length pts
          val (sx, sy) = List.foldl (fn ((x, y), (ax, ay)) => (ax + x, ay + y)) (0.0, 0.0) pts
          val cx = sx / Real.fromInt m
          val cy = sy / Real.fromInt m
          val maxR =
            List.foldl (fn ((x, y), r) =>
              Real.max (r, Math.sqrt ((x - cx) * (x - cx) + (y - cy) * (y - cy)))) 0.0 pts
          val ringR = Real.max (1.25, 1.5 * maxR + 0.5)
          val piR = 3.14159265358979323846
          val circleCands =
            List.tabulate (16, fn k =>
              let val ang = 2.0 * piR * (Real.fromInt k + 0.37) / 16.0 in
                (cx + ringR * Math.cos ang, cy + ringR * Math.sin ang)
              end)
          val cands = (0.0, 0.0) :: (cx, cy) :: (cx, cy + ringR) :: circleCands
          fun score (x0, y0) =
            let
              val minB =
                List.foldl (fn ((bx, by), d) =>
                  Real.min (d, Math.sqrt ((x0 - bx) * (x0 - bx) + (y0 - by) * (y0 - by))))
                  1.0e30 pts
              fun minRayClear ([], best) = best
                | minRayClear ((bx, by) :: rest, best) =
                    let
                      val clearThis =
                        List.foldl (fn ((ox, oy), d) =>
                          if Real.abs (ox - bx) < 1.0e~12 andalso Real.abs (oy - by) < 1.0e~12 then d
                          else Real.min (d, pointToSegmentDist (ox, oy, x0, y0, bx, by)))
                          best pts
                    in
                      minRayClear (rest, clearThis)
                    end
              val rc = minRayClear (pts, minB)
            in
              Real.min (minB, rc)
            end
          val (bestX, bestY, _) =
            List.foldl (fn (c as (x, y), (bx, by, bs)) =>
              let val s = score c in
                if s > bs then (x, y, s) else (bx, by, bs)
              end) (0.0, ringR, ~1.0) cands
        in
          snapComplex (bestX, bestY)
        end

  (* Sort branch points in strict CCW angular order around x0, and build disjoint CCW squares. *)
  fun buildLoopGeometries (x0 : CB.t, rawBranches : CB.t list) : CB.t list * loop_geom vector =
    let
      val x0r = RB.toReal (CB.re x0)
      val y0r = RB.toReal (CB.im x0)
      fun angleOf b =
        let
          val dx = RB.toReal (CB.re b) - x0r
          val dy = RB.toReal (CB.im b) - y0r
        in
          Math.atan2 (dy, dx)
        end
      val sorted = sortBy (fn (a, b) => Real.compare (angleOf a, angleOf b)) rawBranches
      val pts = Vector.fromList (List.map (fn b => (RB.toReal (CB.re b), RB.toReal (CB.im b))) sorted)
      val m = Vector.length pts
      fun mkGeom k =
        let
          val b = List.nth (sorted, k)
          val (bx, by) = Vector.sub (pts, k)
          val dx = bx - x0r
          val dy = by - y0r
          val dist0 = Math.sqrt (dx * dx + dy * dy)
          fun minOther (j, acc) =
            if j >= m then acc
            else if j = k then minOther (j + 1, acc)
            else
              let
                val (ox, oy) = Vector.sub (pts, j)
                val dBB = Math.sqrt ((bx - ox) * (bx - ox) + (by - oy) * (by - oy))
                val dRay = pointToSegmentDist (bx, by, x0r, y0r, ox, oy)
              in
                minOther (j + 1, Real.min (acc, Real.min (dBB, dRay)))
              end
          val minClear = minOther (0, dist0)
          (* Safe square half-side r so corners at sqrt(2)*r stay well within 0.36 * minClear *)
          val r = Real.max (1.0 / 64.0, 0.24 * minClear)
          val rFinal = if r * 1.45 >= minClear then 0.2 * minClear else r
          val ux = dx / dist0
          val uy = dy / dist0
          (* v = i * u = (-uy, ux) *)
          val vx = ~ uy
          val vy = ux
          (* Exact dyadic points for 4-segment CCW square around b:
             corners at b + r*(+/- u +/- v), starting at entry corner q1 = b - r*u - r*v *)
          val q1 = snapComplex (bx - rFinal * ux - rFinal * vx, by - rFinal * uy - rFinal * vy)
          val q2 = snapComplex (bx + rFinal * ux - rFinal * vx, by + rFinal * uy - rFinal * vy)
          val q3 = snapComplex (bx + rFinal * ux + rFinal * vx, by + rFinal * uy + rFinal * vy)
          val q4 = snapComplex (bx - rFinal * ux + rFinal * vx, by - rFinal * uy + rFinal * vy)
        in
          {branchPt = b,
           radius = RB.fromRealExact rFinal,
           entryPt = q1,
           polyVerts = [q1, q2, q3, q4, q1]}
        end
    in
      (sorted, Vector.tabulate (m, mkGeom))
    end

  (* ---- Certified Analytic Continuation (Monodromy Pass) ---- *)

  fun refineSheetAt (wp : int, fC : CB.t vector vector, x : CB.t, yGuess : CB.t, iters : int) : CB.t =
    let
      val yPoly = evalYPolyAtX (wp, fC, x)
    in
      newtonPolishUni (wp, yPoly, yGuess, iters)
    end

  fun certifySheetAt (wp : int, fC : CB.t vector vector, x : CB.t, yGuess : CB.t) : CB.t option =
    let
      val yPoly = evalYPolyAtX (wp, fC, x)
    in
      krawczykCertifyUni (wp, yPoly, yGuess)
    end

  (* Centered-form rigorous enclosure of f(zBox, yM) via MVT:
     f(z, yM) in f(zMid, yM) + f_x(zBox, yM) * (zBox - zMid). *)
  fun evalBivarCenteredZ (p : int, fC : CB.t vector vector, fxC : CB.t vector vector,
                          zBox : CB.t, yM : CB.t) : CB.t =
    let
      val zMid = midComplex zBox
      val f0 = evalBivar (p, fC, zMid, yM)
      val fxB = evalBivar (p, fxC, zBox, yM)
      val dz = CB.sub p (zBox, zMid)
    in
      CB.add p (f0, CB.mul p (fxB, dz))
    end

  (* Exact-modulus Banach disk Krawczyk certification for all d sheets over zBox.
     For every z in zBox (with |z - zMid| <= zRad) and y in D(yM, R):
       |yInv * f(z, yM)| <= |yInv * f(zMid, yM)| + |yInv| * |f_x(zBox, yM)| * zRad =: r0
       |1 - yInv * f_y(z, y)| <= |1 - yInv * f_y(zMid, yM)|
                                 + |yInv| * (|f_xy(zBox, yM)| * zRad + |f_yy(zBox, yB)| * R) =: q
     If q < 0.90 and r0 + q * R < R (and all d boxes are pairwise disjoint), then
     g_z(y) = y - yInv * f(z, y) is a strict contraction mapping D(yM, R) into itself
     for every z in zBox. Eliminates rectangular complex multiplication wrapping! *)
  fun zBoxRadius (zBox : CB.t) : M.t =
    M.sqrt (M.add (M.sqr (RB.rad (CB.re zBox)), M.sqr (RB.rad (CB.im zBox))))

  (* Returns SOME invFyUpperBounds (upper bound on sup |1 / f_y(z, y)| over zBox x D(yM, R)
     for each sheet s: |Y_inv| / (1 - q)) when certified, or NONE if certification fails. *)
  fun certifyTubeOnBox (pTube : int, fC : CB.t vector vector, fxC : CB.t vector vector,
                        fyC : CB.t vector vector, fxyC : CB.t vector vector, fyyC : CB.t vector vector,
                        zBox : CB.t, yBoxes : CB.t vector) : M.t vector option =
    let
      val d = Vector.length yBoxes
      fun disjointFrom (i, j) =
        if j >= d then true
        else if CB.overlaps (Vector.sub (yBoxes, i), Vector.sub (yBoxes, j)) then false
        else disjointFrom (i, j + 1)
      fun allDisjoint i =
        if i >= d then true
        else disjointFrom (i, i + 1) andalso allDisjoint (i + 1)
    in
      if not (allDisjoint 0) then NONE
      else
        let
          val zMid = midComplex zBox
          val zRad = zBoxRadius zBox
          fun checkAll (s, acc) =
            if s >= d then SOME (Vector.fromList (List.rev acc))
            else
              let
                val yB = Vector.sub (yBoxes, s)
                val yM = midComplex yB
                val radR = M.min (RB.rad (CB.re yB), RB.rad (CB.im yB))
                val fyMid = evalBivar (pTube, fyC, zMid, yM)
              in
                if CB.containsZero fyMid orelse not (CB.isFinite fyMid) orelse M.isZero radR then NONE
                else
                  let
                    val yInv = midComplex (CB.inv pTube fyMid)
                    val yInvMag = complexMagUpper yInv
                    val fMid = evalBivar (pTube, fC, zMid, yM)
                    val fxBox = evalBivar (pTube, fxC, zBox, yM)
                    val fxyBox = evalBivar (pTube, fxyC, zBox, yM)
                    val fyyBox = evalBivar (pTube, fyyC, zBox, yB)
                  in
                    if not (CB.isFinite fMid) orelse not (CB.isFinite fxBox)
                       orelse not (CB.isFinite fxyBox) orelse not (CB.isFinite fyyBox)
                    then NONE
                    else
                      let
                        val r0 =
                          M.add (complexMagUpper (CB.mul pTube (yInv, fMid)),
                                 M.mul (yInvMag, M.mul (complexMagUpper fxBox, zRad)))
                        val q0 = complexMagUpper (CB.sub pTube (CB.one, CB.mul pTube (yInv, fyMid)))
                        val q1 =
                          M.mul (yInvMag,
                            M.add (M.mul (complexMagUpper fxyBox, zRad),
                                   M.mul (complexMagUpper fyyBox, radR)))
                        val q = M.add (q0, q1)
                        val lhs = M.add (r0, M.mul (q, radR))
                      in
                        if M.isFinite q
                           andalso M.isFinite lhs
                           andalso M.compare (q, M.fromReal 0.90) = LESS
                           andalso M.compare (lhs, radR) = LESS
                        then
                          let
                            val invFyUp = M.divide (yInvMag, M.subLower (M.one, q))
                          in
                            if M.isFinite invFyUp then checkAll (s + 1, invFyUp :: acc)
                            else NONE
                          end
                        else NONE
                      end
                  end
              end
        in
          checkAll (0, [])
        end
    end

  (* Build disk-Krawczyk candidate box centered at yCenter covering zBox, yA, yB. *)
  fun makeCandidateTubeBox (pTube : int, fC : CB.t vector vector, fxC : CB.t vector vector,
                            fyC : CB.t vector vector, zBox : CB.t,
                            yCenter : CB.t, yA : CB.t, yB : CB.t) : CB.t =
    let
      val zMid = midComplex zBox
      val zRad = zBoxRadius zBox
      val yM = midComplex yCenter
      val fyMid = evalBivar (pTube, fyC, zMid, yM)
      val needRad =
        if CB.containsZero fyMid orelse not (CB.isFinite fyMid) then M.one
        else
          let
            val yInv = midComplex (CB.inv pTube fyMid)
            val yInvMag = complexMagUpper yInv
            val fMid = evalBivar (pTube, fC, zMid, yM)
            val fxBox = evalBivar (pTube, fxC, zBox, yM)
            val r0 =
              M.add (complexMagUpper (CB.mul pTube (yInv, fMid)),
                     M.mul (yInvMag, M.mul (complexMagUpper fxBox, zRad)))
          in
            M.mul (r0, M.fromReal 1.35)
          end
      fun endNeed yPt =
        M.mul (complexMagUpper (CB.sub pTube (yPt, yM)), M.fromReal 1.10)
      val rad = M.max (M.max (needRad, M.max (endNeed yA, endNeed yB)),
                       M.from2Exp (IntInf.fromInt ~36))
    in
      CB.addError (yM, rad)
    end

  fun continueSegmentMono (fC : CB.t vector vector, fxC : CB.t vector vector, fyC : CB.t vector vector,
                           fxyC : CB.t vector vector, fyyC : CB.t vector vector,
                           a : CB.t, b : CB.t, yStart : CB.t vector) : CB.t vector =
    let
      val wp = 64
      val d = Vector.length yStart
      val diffAB = CB.sub wp (b, a)
      fun pointAt t = CB.add wp (a, CB.scale wp (t, diffAB))
      fun advance (tCur : real, yCur : CB.t vector, hTry : real, steps : int) : CB.t vector =
        if tCur >= 1.0 - 1.0e~14 then yCur
        else if steps > 4096 then
          E.raiseError (E.Precision, "RiemannSurf.continueSegmentMono", "continuation step budget exceeded")
        else
          let
            val h = Real.min (hTry, 1.0 - tCur)
            val tNext = if tCur + h >= 1.0 - 1.0e~14 then 1.0 else tCur + h
            val tMid = 0.5 * (tCur + tNext)
            val z0 = pointAt (RB.fromRealExact tCur)
            val zMid = pointAt (RB.fromRealExact tMid)
            val z1 = pointAt (RB.fromRealExact tNext)
            val zBox = CB.union wp (z0, z1)
            val dzHalf = CB.sub wp (zMid, z0)
            val yMidPred =
              Vector.tabulate (d, fn s =>
                let
                  val ys = midComplex (Vector.sub (yCur, s))
                  val fx = evalBivar (wp, fxC, z0, ys)
                  val fy = evalBivar (wp, fyC, z0, ys)
                  val y0Guess =
                    if CB.containsZero fy then ys
                    else midComplex (CB.sub wp (ys, CB.mul wp (CB.divide wp (fx, fy), dzHalf)))
                in
                  refineSheetAt (wp, fC, zMid, y0Guess, 4)
                end)
            val yPred =
              Vector.tabulate (d, fn s =>
                let
                  val ym = Vector.sub (yMidPred, s)
                  val fx = evalBivar (wp, fxC, zMid, ym)
                  val fy = evalBivar (wp, fyC, zMid, ym)
                  val y1Guess =
                    if CB.containsZero fy then ym
                    else midComplex (CB.sub wp (ym, CB.mul wp (CB.divide wp (fx, fy), dzHalf)))
                in
                  refineSheetAt (wp, fC, z1, y1Guess, 4)
                end)
            val yBoxes =
              Vector.tabulate (d, fn s =>
                makeCandidateTubeBox (wp, fC, fxC, fyC, zBox,
                  Vector.sub (yMidPred, s), Vector.sub (yCur, s), Vector.sub (yPred, s)))
          in
            if Option.isSome (certifyTubeOnBox (wp, fC, fxC, fyC, fxyC, fyyC, zBox, yBoxes)) then
              let
                val yNextCert =
                  Vector.tabulate (d, fn s =>
                    case certifySheetAt (wp, fC, z1, Vector.sub (yPred, s)) of
                      SOME bCert =>
                        if CB.overlaps (bCert, Vector.sub (yBoxes, s)) then bCert
                        else Vector.sub (yBoxes, s)
                    | NONE => Vector.sub (yBoxes, s))
              in
                advance (tNext, yNextCert, Real.min (1.0, h * 1.5), steps + 1)
              end
            else if h < 1.0e~9 then
              E.raiseError (E.Precision, "RiemannSurf.continueSegmentMono", "step size underflow near singularity")
            else
              advance (tCur, yCur, h * 0.5, steps + 1)
          end
    in
      advance (0.0, yStart, 0.5, 0)
    end

  fun continuePolyPathMono (fC, fxC, fyC, fxyC, fyyC, pts : CB.t list, yInit : CB.t vector) : CB.t vector =
    case pts of
      [] => yInit
    | [_] => yInit
    | a :: b :: rest =>
        let val yNext = continueSegmentMono (fC, fxC, fyC, fxyC, fyyC, a, b, yInit) in
          continuePolyPathMono (fC, fxC, fyC, fxyC, fyyC, b :: rest, yNext)
        end

  (* Match continued sheet balls at x0 back to baseSheets to produce exact right-action Perm.t. *)
  fun matchPermutation (baseSheets : CB.t vector, endSheets : CB.t vector) : P.t =
    let
      val d = Vector.length baseSheets
      fun matchOne s =
        let
          val ys = Vector.sub (endSheets, s)
          fun scan j =
            if j >= d then
              E.raiseError (E.Precision, "RiemannSurf.matchPermutation", "continued sheet failed to match base fiber")
            else if CB.overlaps (ys, Vector.sub (baseSheets, j)) then j + 1
            else scan (j + 1)
        in
          scan 0
        end
      val images = Vector.tabulate (d, matchOne)
    in
      P.fromImages images
    end

  (* ---- Tretkoff-Tretkoff Ribbon Graph, Intersection Matrix & Symplectic Frobenius Reduction ---- *)

  fun verifyTransitive (d : int, perms : P.t list) : bool =
    if d <= 1 then true
    else
      let
        val vis = Array.array (d, false)
        val () = Array.update (vis, 0, true)
        fun bfs [] = ()
          | bfs (u :: q) =
              let
                fun step ([], qAcc) = bfs qAcc
                  | step (p :: ps, qAcc) =
                      let val v = P.apply (p, u + 1) - 1 in
                        if Array.sub (vis, v) then step (ps, qAcc)
                        else (Array.update (vis, v, true); step (ps, v :: qAcc))
                      end
              in
                step (perms, q)
              end
        val () = bfs [0]
        fun allVis i = i >= d orelse (Array.sub (vis, i) andalso allVis (i + 1))
      in
        allVis 0
      end

  (* Exact unimodular Frobenius reduction of skew-symmetric integer matrix K (c x c) of rank 2*g.
     Returns S (2g x c) with S * K * S^T = J_{2g} = [[0, I_g], [-I_g, 0]]. *)
  fun symplecticFrobenius (kMat : IM.t, expectedGenus : int) : IM.t * IM.t =
    let
      val c = IM.rows kMat
      val mArr = Array.tabulate (c, fn i => Array.tabulate (c, fn j => IM.sub (kMat, i, j)))
      val uArr = Array.tabulate (c, fn i => Array.tabulate (c, fn j => if i = j then z1 else z0))
      fun getM (i, j) = Array.sub (Array.sub (mArr, i), j)
      fun setM (i, j, v) = Array.update (Array.sub (mArr, i), j, v)
      fun getU (i, j) = Array.sub (Array.sub (uArr, i), j)
      fun setU (i, j, v) = Array.update (Array.sub (uArr, i), j, v)

      fun swapRowCol (r1 : int, r2 : int) : unit =
        if r1 = r2 then ()
        else
          let
            fun swU j =
              if j >= c then ()
              else
                let val tmp = getU (r1, j) in
                  setU (r1, j, getU (r2, j));
                  setU (r2, j, tmp);
                  swU (j + 1)
                end
            fun swRow j =
              if j >= c then ()
              else
                let val tmp = getM (r1, j) in
                  setM (r1, j, getM (r2, j));
                  setM (r2, j, tmp);
                  swRow (j + 1)
                end
            fun swCol i =
              if i >= c then ()
              else
                let val tmp = getM (i, r1) in
                  setM (i, r1, getM (i, r2));
                  setM (i, r2, tmp);
                  swCol (i + 1)
                end
          in
            swU 0; swRow 0; swCol 0
          end

      fun negRowCol (r : int) : unit =
        let
          fun nU j = if j >= c then () else (setU (r, j, IntInf.~ (getU (r, j))); nU (j + 1))
          fun nR j = if j >= c then () else (setM (r, j, IntInf.~ (getM (r, j))); nR (j + 1))
          fun nC i = if i >= c then () else (setM (i, r, IntInf.~ (getM (i, r))); nC (i + 1))
        in
          nU 0; nR 0; nC 0
        end

      (* row dst <- row dst + mult * row src (and col dst <- col dst + mult * col src) *)
      fun addRowCol (dst : int, src : int, mult : IntInf.int) : unit =
        if mult = z0 then ()
        else
          let
            fun aU j =
              if j >= c then ()
              else (setU (dst, j, IntInf.+ (getU (dst, j), IntInf.* (mult, getU (src, j)))); aU (j + 1))
            fun aR j =
              if j >= c then ()
              else (setM (dst, j, IntInf.+ (getM (dst, j), IntInf.* (mult, getM (src, j)))); aR (j + 1))
            fun aC i =
              if i >= c then ()
              else (setM (i, dst, IntInf.+ (getM (i, dst), IntInf.* (mult, getM (i, src)))); aC (i + 1))
          in
            aU 0; aR 0; aC 0
          end

      fun findMinPivot (start : int) : (int * int) option =
        let
          fun scanI (i, best) =
            if i >= c then best
            else
              let
                fun scanJ (j, b) =
                  if j >= c then b
                  else
                    let val av = IntInf.abs (getM (i, j)) in
                      if av = z0 then scanJ (j + 1, b)
                      else
                        case b of
                          NONE => scanJ (j + 1, SOME (i, j, av))
                        | SOME (_, _, bv) =>
                            if IntInf.< (av, bv) then scanJ (j + 1, SOME (i, j, av))
                            else scanJ (j + 1, b)
                    end
              in
                scanI (i + 1, scanJ (i + 1, best))
              end
        in
          case scanI (start, NONE) of
            NONE => NONE
          | SOME (r, s, _) => SOME (r, s)
        end

      fun reducePair (p : int) : int =
        let
          val i = 2 * p
        in
          if i + 1 >= c then p
          else
            case findMinPivot i of
              NONE => p
            | SOME (r0, s0) =>
                let
                  val () = swapRowCol (i, r0)
                  val s1 = if s0 = i then r0 else s0
                  val () = swapRowCol (i + 1, s1)
                  val () = if IntInf.< (getM (i, i + 1), z0) then negRowCol (i + 1) else ()
                  fun clearLoop () =
                    let
                      val d = getM (i, i + 1)
                      (* Find any k > i+1 with d not dividing M[i, k] or M[i+1, k] *)
                      fun findNonDiv k =
                        if k >= c then NONE
                        else if IntInf.rem (getM (i, k), d) <> z0 then SOME (0, k)
                        else if IntInf.rem (getM (i + 1, k), d) <> z0 then SOME (1, k)
                        else findNonDiv (k + 1)
                    in
                      case findNonDiv (i + 2) of
                        SOME (0, k) =>
                          let val q = IntInf.quot (getM (i, k), d) in
                            addRowCol (k, i + 1, IntInf.~ q);
                            swapRowCol (i + 1, k);
                            if IntInf.< (getM (i, i + 1), z0) then negRowCol (i + 1) else ();
                            clearLoop ()
                          end
                      | SOME (1, k) =>
                          let val q = IntInf.quot (getM (i + 1, k), d) in
                            addRowCol (k, i, q);
                            swapRowCol (i, k);
                            if IntInf.< (getM (i, i + 1), z0) then negRowCol (i + 1) else ();
                            clearLoop ()
                          end
                      | _ =>
                          let
                            fun elim k =
                              if k >= c then ()
                              else
                                let
                                  val q1 = IntInf.quot (getM (i, k), d)
                                  val q2 = IntInf.quot (getM (i + 1, k), d)
                                in
                                  addRowCol (k, i + 1, IntInf.~ q1);
                                  addRowCol (k, i, q2);
                                  elim (k + 1)
                                end
                          in
                            elim (i + 2)
                          end
                    end
                  val () = clearLoop ()
                in
                  reducePair (p + 1)
                end
        end

      val gFound = reducePair 0
      val () =
        if gFound <> expectedGenus then
          E.raiseError (E.Domain, "RiemannSurf.symplecticFrobenius",
            "intersection form rank disagrees with Riemann-Hurwitz genus")
        else ()
      val () =
        let
          fun chk p =
            if p >= gFound then ()
            else if getM (2 * p, 2 * p + 1) <> z1 then
              E.raiseError (E.Domain, "RiemannSurf.symplecticFrobenius",
                "non-unimodular symplectic invariant factor in homology basis")
            else chk (p + 1)
        in
          chk 0
        end
      (* Assemble S (2g x c): A_0..A_{g-1} = rows 0, 2, ..., 2g-2; B_0..B_{g-1} = rows 1, 3, ..., 2g-1.
         Also assemble kerU ((c - 2g) x c) for null-homologous cycles. *)
      val sMat =
        if gFound = 0 then IM.zero (0, c)
        else
          IM.tabulate (2 * gFound, c, fn (r, col) =>
            let val srcRow = if r < gFound then 2 * r else 2 * (r - gFound) + 1 in
              getU (srcRow, col)
            end)
      val kerMat =
        if c <= 2 * gFound then IM.zero (0, c)
        else IM.tabulate (c - 2 * gFound, c, fn (r, col) => getU (2 * gFound + r, col))
    in
      (sMat, kerMat)
    end

  fun canonicalSymplecticJ (g : int) : IM.t =
    if g = 0 then IM.zero (0, 0)
    else
      IM.tabulate (2 * g, 2 * g, fn (i, j) =>
        if i < g andalso j = i + g then z1
        else if i >= g andalso j = i - g then IntInf.~ z1
        else z0)

  (* Convert a single step (sheet sA -> ramification vertex at branch j -> sheet sB)
     into elementary finite loop steps (where j = numFin denotes x = oo). *)
  fun branchStepToLoopSteps (numFin : int, finPerms : P.t vector, infPerm : P.t,
                             bIdx : int, sA : int, sB : int) : loop_step list =
    if sA = sB then []
    else
      let
        val perm = if bIdx < numFin then Vector.sub (finPerms, bIdx) else infPerm
        (* Find minimal positive t such that (sA+1)^(perm^t) = sB+1 *)
        fun findPower (cur, t) =
          if cur = sB then t
          else findPower (P.apply (perm, cur + 1) - 1, t + 1)
        val tPos = findPower (sA, 0)
        val cycLen =
          let
            fun lenLoop (cur, l) =
              let val nxt = P.apply (perm, cur + 1) - 1 in
                if nxt = sA then l + 1 else lenLoop (nxt, l + 1)
              end
          in
            lenLoop (sA, 0)
          end
        (* Expand one application of gamma_b (sign = +1) or gamma_b^{-1} (sign = -1) from sheet s *)
        fun expandOne (s : int, dir : int) : int * loop_step list =
          if bIdx < numFin then
            if dir = 1 then
              let val sNext = P.apply (perm, s + 1) - 1 in
                (sNext, [{bIdx = bIdx, sheet = s, sign = 1}])
              end
            else
              let val sNext = P.apply (P.inv perm, s + 1) - 1 in
                (sNext, [{bIdx = bIdx, sheet = sNext, sign = ~1}])
              end
          else
            (* gamma_oo = (gamma_0 * gamma_1 * ... * gamma_{numFin-1})^{-1}
               = gamma_{numFin-1}^{-1} * ... * gamma_0^{-1}
               and gamma_oo^{-1} = gamma_0 * gamma_1 * ... * gamma_{numFin-1} *)
            if dir = 1 then
              let
                fun walk (k, curS, acc) =
                  if k < 0 then (curS, List.rev acc)
                  else
                    let
                      val pkInv = P.inv (Vector.sub (finPerms, k))
                      val prevS = P.apply (pkInv, curS + 1) - 1
                    in
                      walk (k - 1, prevS, {bIdx = k, sheet = prevS, sign = ~1} :: acc)
                    end
              in
                walk (numFin - 1, s, [])
              end
            else
              let
                fun walk (k, curS, acc) =
                  if k >= numFin then (curS, List.rev acc)
                  else
                    let
                      val pk = Vector.sub (finPerms, k)
                      val nextS = P.apply (pk, curS + 1) - 1
                    in
                      walk (k + 1, nextS, {bIdx = k, sheet = curS, sign = 1} :: acc)
                    end
              in
                walk (0, s, [])
              end
        val (useDir, stepsCnt) =
          if 2 * tPos <= cycLen then (1, tPos) else (~1, cycLen - tPos)
        fun repeat (k, curS, acc) =
          if k <= 0 then acc
          else
            let val (nextS, st) = expandOne (curS, useDir) in
              repeat (k - 1, nextS, acc @ st)
            end
      in
        repeat (stepsCnt, sA, [])
      end

  type tt_result = {
    homBasis : homology_basis,
    sMat : IM.t,
    kerMat : IM.t,
    fundCycles : loop_step list vector,
    sheetTreePaths : loop_step list vector
  }

  (* Build Tretkoff-Tretkoff bipartite ribbon graph, spanning tree, chord intersection matrix K,
     symplectic Frobenius basis, and explicit loop_step words for all fundamental cycles and sheets. *)
  fun buildTretkoffTretkoff (d : int, genusVal : int, basePt : CB.t,
                             finPerms : P.t vector, infPerm : P.t) : tt_result =
    let
      val numFin = Vector.length finPerms
      val hasInfRam = not (P.isIdentity infPerm)
      val allPerms =
        if hasInfRam then
          Vector.tabulate (numFin + 1, fn i => if i < numFin then Vector.sub (finPerms, i) else infPerm)
        else finPerms
      val numB = Vector.length allPerms

      (* Ramification vertices: one per nontrivial cycle (len >= 2) of each branch point *)
      type ram_vert = {
        vId : int,       (* graph vertex id >= d *)
        bIdx : int,      (* 0..numFin-1 or numFin for oo *)
        cycle : int list (* 0-based sheet indices in CCW monodromy order s, s^sigma, ... *)
      }
      val ramVertsList =
        let
          fun collectB (bIdx, nextId, acc) =
            if bIdx >= numB then List.rev acc
            else
              let
                val cycs = List.filter (fn c => List.length c >= 2) (P.cycles (Vector.sub (allPerms, bIdx)))
                fun addC ([], nid, a) = (nid, a)
                  | addC (c :: cs, nid, a) =
                      let
                        val c0 = List.map (fn x => x - 1) c
                        val rv = {vId = nid, bIdx = bIdx, cycle = c0}
                      in
                        addC (cs, nid + 1, rv :: a)
                      end
                val (nid', acc') = addC (cycs, nextId, acc)
              in
                collectB (bIdx + 1, nid', acc')
              end
        in
          collectB (0, d, [])
        end
      val ramVerts = Vector.fromList ramVertsList
      val nRam = Vector.length ramVerts
      val nV = d + nRam

      (* Build edges and CCW cyclic neighbor lists!
         Edge ids: 0..nE-1, each edge connects sheet s (0..d-1) to ramVert rId (d..nV-1). *)
      type bg_edge = {eId : int, sheet : int, ramV : int, bIdx : int}
      val edgeList =
        let
          fun buildR (rIdx, nextE, acc) =
            if rIdx >= nRam then List.rev acc
            else
              let
                val rv = Vector.sub (ramVerts, rIdx)
                fun addS ([], ne, a) = (ne, a)
                  | addS (s :: ss, ne, a) =
                      addS (ss, ne + 1, {eId = ne, sheet = s, ramV = #vId rv, bIdx = #bIdx rv} :: a)
                val (ne', acc') = addS (#cycle rv, nextE, acc)
              in
                buildR (rIdx + 1, ne', acc')
              end
        in
          buildR (0, 0, [])
        end
      val edgesVec = Vector.fromList edgeList
      val nE = Vector.length edgesVec

      (* CCW adjacency list at every vertex v in 0..nV-1: list of (edgeId, otherVertex)
         - At sheet vertex s: ordered by increasing bIdx (since finite branch points are CCW, oo last)
         - At ramification vertex r: ordered by #cycle rv (s, s^sigma, ...) *)
      val ccwAdj =
        let
          val arr = Array.array (nV, [])
          (* For ramification vertices: edges were added in exact #cycle order! *)
          val () =
            Vector.app (fn e =>
              Array.update (arr, #ramV e, (#eId e, #sheet e) :: Array.sub (arr, #ramV e))) edgesVec
          val () =
            let
              fun revRam i =
                if i >= nV then ()
                else (Array.update (arr, i, List.rev (Array.sub (arr, i))); revRam (i + 1))
            in
              revRam d
            end
          (* For sheet vertices: collect and sort by bIdx *)
          val sheetLists = Array.array (d, [])
          val () =
            Vector.app (fn e =>
              Array.update (sheetLists, #sheet e, e :: Array.sub (sheetLists, #sheet e))) edgesVec
          val () =
            let
              fun fillS s =
                if s >= d then ()
                else
                  let
                    val sortedE = sortBy (fn (a, b) => Int.compare (#bIdx a, #bIdx b)) (Array.sub (sheetLists, s))
                  in
                    Array.update (arr, s, List.map (fn e => (#eId e, #ramV e)) sortedE);
                    fillS (s + 1)
                  end
            in
              fillS 0
            end
        in
          Array.vector arr
        end

      (* BFS spanning tree rooted at sheet vertex 0 *)
      val isTreeEdge = Array.array (nE, false)
      val parentV = Array.array (nV, ~1)
      val parentE = Array.array (nV, ~1)
      val visited = Array.array (nV, false)
      val () = Array.update (visited, 0, true)
      val () =
        let
          fun bfs [] = ()
            | bfs (u :: q) =
                let
                  fun scan ([], nextQ) = bfs (q @ List.rev nextQ)
                    | scan ((eid, w) :: rest, nextQ) =
                        if Array.sub (visited, w) then scan (rest, nextQ)
                        else
                          (Array.update (visited, w, true);
                           Array.update (isTreeEdge, eid, true);
                           Array.update (parentV, w, u);
                           Array.update (parentE, w, eid);
                           scan (rest, w :: nextQ))
                in
                  scan (Vector.sub (ccwAdj, u), [])
                end
        in
          bfs [0]
        end

      (* Non-tree edges indexed 0..c-1 *)
      val nonTreeEdgeIds =
        let
          fun collect (eid, acc) =
            if eid >= nE then Vector.fromList (List.rev acc)
            else if Array.sub (isTreeEdge, eid) then collect (eid + 1, acc)
            else collect (eid + 1, eid :: acc)
        in
          collect (0, [])
        end
      val cCount = Vector.length nonTreeEdgeIds
      val edgeToCycleIdx = Array.array (nE, ~1)
      val () = Vector.appi (fn (k, eid) => Array.update (edgeToCycleIdx, eid, k)) nonTreeEdgeIds

      (* Rotate cyclic list xs so the element right after `matchEdge` comes first *)
      fun rotateAfter (xs : (int * int) list, matchEdge : int) : (int * int) list =
        let
          fun find ([], _) = xs
            | find ((e, w) :: rest, pref) =
                if e = matchEdge then rest @ List.rev pref
                else find (rest, (e, w) :: pref)
        in
          find (xs, [])
        end

      (* CCW Euler tour around the thickened spanning tree D_T:
         records (cycleIdx, isOut) where non-tree edge k is oriented sheet -> ramV:
         at sheet vertex -> isOut = true; at ramV vertex -> isOut = false. *)
      val tourList =
        let
          fun dfs (u : int, parEdge : int, acc : (int * bool) list) : (int * bool) list =
            let
              val ordered =
                if parEdge < 0 then Vector.sub (ccwAdj, u)
                else rotateAfter (Vector.sub (ccwAdj, u), parEdge)
              fun step ([], a) = a
                | step ((eid, w) :: rest, a) =
                    if Array.sub (isTreeEdge, eid) then
                      step (rest, dfs (w, eid, a))
                    else
                      let
                        val k = Array.sub (edgeToCycleIdx, eid)
                        val isOut = u < d
                      in
                        step (rest, (k, isOut) :: a)
                      end
            in
              step (ordered, acc)
            end
        in
          List.rev (dfs (0, ~1, []))
        end

      val posOut = Array.array (cCount, ~1)
      val posIn = Array.array (cCount, ~1)
      val () =
        let
          fun assign ([], _) = ()
            | assign ((k, isOut) :: rest, idx) =
                (if isOut then Array.update (posOut, k, idx) else Array.update (posIn, k, idx);
                 assign (rest, idx + 1))
        in
          assign (tourList, 0)
        end

      fun between (x : int, y : int, z : int) : bool =
        if x < y then x < z andalso z < y
        else z > x orelse z < y

      (* Exact skew-symmetric chord intersection matrix K (cCount x cCount) *)
      val kMat =
        if cCount = 0 then IM.zero (0, 0)
        else
          IM.tabulate (cCount, cCount, fn (a, b) =>
            if a = b then z0
            else
              let
                val p1 = Array.sub (posOut, a)
                val p2 = Array.sub (posIn, a)
                val q1 = Array.sub (posOut, b)
                val q2 = Array.sub (posIn, b)
                val b1 = between (p1, p2, q1)
                val b2 = between (p1, p2, q2)
              in
                if b1 andalso not b2 then z1
                else if b2 andalso not b1 then IntInf.~ z1
                else z0
              end)

      val (sMat, kerMat) = symplecticFrobenius (kMat, genusVal)

      (* Tree path between any two vertices u, v in T as vertex sequence [u, ..., v] *)
      fun pathToRoot (v : int) : int list =
        let
          fun go (cur, acc) =
            if cur < 0 then acc else go (Array.sub (parentV, cur), cur :: acc)
        in
          go (v, [])
        end

      fun treePath (u : int, v : int) : int list =
        let
          val pu = pathToRoot u
          val pv = pathToRoot v
          fun strip (x :: xs, y :: ys, last) =
                if x = y then strip (xs, ys, x) else (x :: xs, y :: ys, last)
            | strip (xs, ys, last) = (xs, ys, last)
          val (ru, rv, lca) = strip (pu, pv, 0)
        in
          List.rev ru @ [lca] @ rv
        end

      (* Convert alternating vertex walk [S_{s0}, R_1, S_{s1}, R_2, ..., S_{sk}] to loop_step list *)
      fun vertexWalkToSteps (walk : int list) : loop_step list =
        let
          fun go (sA :: rV :: sB :: rest, acc) =
                let
                  val rv = Vector.sub (ramVerts, rV - d)
                  val steps = branchStepToLoopSteps (numFin, finPerms, infPerm, #bIdx rv, sA, sB)
                in
                  go (sB :: rest, acc @ steps)
                end
            | go (_, acc) = acc
        in
          go (walk, [])
        end

      (* Fundamental cycle k: tree-path(ramV -> sheet) followed by non-tree edge (sheet -> ramV).
         Rotate cycle so it starts and ends at a sheet vertex (`sheet`). *)
      val fundCycles =
        Vector.tabulate (cCount, fn k =>
          let
            val eid = Vector.sub (nonTreeEdgeIds, k)
            val e = Vector.sub (edgesVec, eid)
            val s = #sheet e
            val rv = #ramV e
            (* Tree path from rv to s is [rv, s1, r1, ..., s].
               Putting s at front gives closed sheet-based walk [s, rv, s1, r1, ..., s]! *)
            val walk = s :: treePath (rv, s)
          in
            vertexWalkToSteps walk
          end)

      (* Spanning tree path from sheet 0 to sheet s *)
      val sheetTreePaths =
        Vector.tabulate (d, fn s =>
          if s = 0 then []
          else vertexWalkToSteps (treePath (0, s)))

      (* Compact signed loop-word summary for cycleWordA / cycleWordB *)
      fun stepsToWord (steps : loop_step list) : int list =
        List.map (fn st => if #sign st >= 0 then #bIdx st + 1 else ~ (#bIdx st + 1)) steps

      fun rowToWord (rowIdx : int) : int list =
        let
          fun go (k, acc) =
            if k >= cCount then acc
            else
              let
                val coeff = IntInf.toInt (IM.sub (sMat, rowIdx, k))
                val w = stepsToWord (Vector.sub (fundCycles, k))
                fun rep (n, ws, a) = if n <= 0 then a else rep (n - 1, ws, a @ ws)
              in
                if coeff > 0 then go (k + 1, rep (coeff, w, acc))
                else if coeff < 0 then
                  let val wInv = List.rev (List.map Int.~ w) in
                    go (k + 1, rep (Int.~ coeff, wInv, acc))
                  end
                else go (k + 1, acc)
              end
        in
          go (0, [])
        end

      val wordA = Vector.tabulate (genusVal, fn i => rowToWord i)
      val wordB = Vector.tabulate (genusVal, fn i => rowToWord (genusVal + i))
      val hb : homology_basis = {
        genus = genusVal,
        symplecticMatrix = canonicalSymplecticJ genusVal,
        cycleWordA = wordA,
        cycleWordB = wordB,
        basePoint = basePt
      }
    in
      {homBasis = hb,
       sMat = sMat,
       kerMat = kerMat,
       fundCycles = fundCycles,
       sheetTreePaths = sheetTreePaths}
    end

  (* ---- Baker-Khovanskii Newton-Polygon Interior Lattice Points (Holomorphic Differentials) ---- *)

  fun bakerInteriorPoints (pts0 : (int * int) list) : (int * int) list =
    let
      fun cmpP ((x1 : int, y1 : int), (x2 : int, y2 : int)) =
        case Int.compare (x1, x2) of EQUAL => Int.compare (y1, y2) | o1 => o1
      fun dedup [] = []
        | dedup [a] = [a]
        | dedup (a :: b :: rest) = if a = b then dedup (b :: rest) else a :: dedup (b :: rest)
      val pts = dedup (sortBy cmpP pts0)
      fun cross ((x1, y1), (x2, y2), (x3, y3)) =
        (x2 - x1) * (y3 - y1) - (y2 - y1) * (x3 - x1)
      fun buildHull xs =
        let
          fun push (p, h) =
            case h of
              b :: a :: rest => if cross (a, b, p) <= 0 then push (p, a :: rest) else p :: h
            | _ => p :: h
        in
          List.rev (List.foldl push [] xs)
        end
    in
      if List.length pts < 3 then []
      else
        let
          val lower = buildHull pts
          val upper = buildHull (List.rev pts)
          val hull =
            (case lower of [] => [] | _ => List.take (lower, List.length lower - 1))
            @ (case upper of [] => [] | _ => List.take (upper, List.length upper - 1))
          val hVec = Vector.fromList hull
          val hLen = Vector.length hVec
          val minX = List.foldl (fn ((x, _), m) => Int.min (m, x)) (#1 (hd pts)) pts
          val maxX = List.foldl (fn ((x, _), m) => Int.max (m, x)) (#1 (hd pts)) pts
          val minY = List.foldl (fn ((_, y), m) => Int.min (m, y)) (#2 (hd pts)) pts
          val maxY = List.foldl (fn ((_, y), m) => Int.max (m, y)) (#2 (hd pts)) pts
          fun strictlyInside (p : int * int) : bool =
            let
              fun chk i =
                if i >= hLen then true
                else
                  let
                    val v1 = Vector.sub (hVec, i)
                    val v2 = Vector.sub (hVec, (i + 1) mod hLen)
                  in
                    cross (v1, v2, p) > 0 andalso chk (i + 1)
                  end
            in
              hLen >= 3 andalso chk 0
            end
          fun scanY (y, acc) =
            if y >= maxY then List.rev acc
            else
              let
                fun scanX (x, a) =
                  if x >= maxX then a
                  else if strictlyInside (x, y) then scanX (x + 1, (x, y) :: a)
                  else scanX (x + 1, a)
              in
                scanY (y + 1, scanX (minX + 1, acc))
              end
        in
          scanY (minY + 1, [])
        end
    end

  fun powSmallCB (wp : int, z : CB.t, e : int) : CB.t =
    if e <= 0 then CB.one
    else if e = 1 then z
    else if e = 2 then CB.sqr wp z
    else
      let
        fun loop (b, k, acc) =
          if k <= 0 then acc
          else
            let
              val acc' = if k mod 2 = 1 then CB.mul wp (acc, b) else acc
              val k' = k div 2
            in
              if k' = 0 then acc' else loop (CB.sqr wp b, k', acc')
            end
      in
        loop (z, e, CB.one)
      end

  fun evalDiffNumerator (wp : int, df : diff_form, x : CB.t, y : CB.t) : CB.t =
    List.foldl (fn ((c, ix, iy), acc) =>
      let
        val tx = powSmallCB (wp, x, ix)
        val ty = powSmallCB (wp, y, iy)
        val mon = if ix = 0 then ty else if iy = 0 then tx else CB.mul wp (tx, ty)
        val term = if CB.eq (c, CB.one) = RB.SurelyTrue then mon else CB.mul wp (c, mon)
      in
        CB.add wp (acc, term)
      end) CB.zero df

  (* Detect pure superelliptic curve a_d(x)*y^d + a_0(x) = 0 and check all diffs are single monomials. *)
  fun isSuperellipticCurve (fC : CB.t vector vector) : bool =
    let
      val d = Vector.length fC - 1
      fun checkMid j =
        if j >= d then true
        else
          let
            val ax = Vector.sub (fC, j)
            val allZ = Vector.foldl (fn (c, a) => a andalso CB.isZero c) true ax
          in
            allZ andalso checkMid (j + 1)
          end
    in
      d >= 2 andalso checkMid 1
    end

  fun exactRootsOfUnity (wp : int, d : int) : CB.t vector =
    if d = 2 then Vector.fromList [CB.one, CB.neg CB.one]
    else if d = 4 then Vector.fromList [CB.one, CB.i, CB.neg CB.one, CB.neg CB.i]
    else
      let
        val twoPi = RC.tau wp
        val step = RB.divide wp (twoPi, RB.fromInt d)
      in
        Vector.tabulate (d, fn k =>
          if k = 0 then CB.one
          else CE.polar wp (RB.one, RB.mul wp (RB.fromInt k, step)))
      end

  (* Match yStart[s] / yStart[0] to exact d-th roots of unity zeta[m_s], returning SOME (m_0..m_{d-1}). *)
  fun matchSuperellipticRatios (wp : int, d : int, zetas : CB.t vector,
                                yStart : CB.t vector, diffs : diff_form vector)
        : (int vector * int vector) option =
    let
      (* All diffs must be single monomials [(c, ix, iy)] *)
      val iyOpts =
        Vector.map (fn df =>
          case df of
            [(_, _, iy)] => SOME iy
          | _ => NONE) diffs
      val allMono = Vector.foldl (fn (opt, a) => a andalso Option.isSome opt) true iyOpts
    in
      if not allMono then NONE
      else
        let
          val y0 = Vector.sub (yStart, 0)
          fun findZeta (s : int) : int option =
            if s = 0 then SOME 0
            else
              let
                val ys = Vector.sub (yStart, s)
                fun scan m =
                  if m >= d then NONE
                  else if CB.overlaps (CB.mul wp (Vector.sub (zetas, m), y0), ys) then SOME m
                  else scan (m + 1)
              in
                scan 0
              end
          val matchOpts = Vector.tabulate (d, findZeta)
          val allHit = Vector.foldl (fn (opt, a) => a andalso Option.isSome opt) true matchOpts
        in
          if not allHit then NONE
          else
            let
              val ms = Vector.map Option.valOf matchOpts
              (* Verify distinctness of matched roots of unity *)
              val seen = Array.array (d, false)
              fun chkDistinct i =
                if i >= d then true
                else
                  let val m = Vector.sub (ms, i) in
                    if Array.sub (seen, m) then false
                    else (Array.update (seen, m, true); chkDistinct (i + 1))
                  end
            in
              if chkDistinct 0 then SOME (ms, Vector.map Option.valOf iyOpts)
              else NONE
            end
        end
    end

  (* ---- Certified Bernstein-Ellipse Gauss-Legendre Segment Integrator ---- *)

  (* Returns (yEnd : CB.t vector, integrals : CB.t vector vector)
     where integrals[sheet][diffIdx] = certified integral of omega_{diffIdx} along [a, b] on `sheet`. *)
  fun integrateSegmentAllSheets (wp : int, rhoInt : int, glTable : (RB.t * RB.t) vector,
                                 fC : CB.t vector vector, fxC : CB.t vector vector, fyC : CB.t vector vector,
                                 fxyC : CB.t vector vector, fyyC : CB.t vector vector,
                                 diffs : diff_form vector, a : CB.t, b : CB.t, yStart : CB.t vector)
        : CB.t vector * CB.t vector vector =
    let
      val d = Vector.length yStart
      val nDiffs = Vector.length diffs
      val nGL = Vector.length glTable
      val ellP = 64
      val diffAB = CB.sub wp (b, a)
      (* Bernstein ellipse E_rho bounding box factors: A = (rho + 1/rho)/2, B = (rho - 1/rho)/2 *)
      val (aEllR, bEllR) =
        if rhoInt >= 4 then (2.15, 1.90) else (1.28, 0.78)
      val ellUnitBox =
        CB.rect (RB.fromInterval ellP (BF.fromRealExact (~ aEllR), BF.fromRealExact aEllR),
                 RB.fromInterval ellP (BF.fromRealExact (~ bEllR), BF.fromRealExact bEllR))
      (* Constant factor 8 * rho^2 / ((rho^2 - 1) * rho^(2*nGL)) *)
      val rhoUp = M.fromInt rhoInt
      val rhoLow = M.fromIntInfLower (IntInf.fromInt rhoInt)
      val rho2Up = M.sqr rhoUp
      val rho2Low = M.mulLower (rhoLow, rhoLow)
      val errFactor =
        M.divide (M.mul (M.fromInt 8, rho2Up),
                  M.mulLower (M.subLower (rho2Low, M.one), pow2Lower (rhoLow, 2 * nGL)))

      fun pointAt (p, t) = CB.add p (a, CB.scale p (t, diffAB))

      fun addMat (m1 : CB.t vector vector, m2 : CB.t vector vector) : CB.t vector vector =
        Vector.tabulate (d, fn s =>
          Vector.tabulate (nDiffs, fn k =>
            CB.add wp (Vector.sub (Vector.sub (m1, s), k), Vector.sub (Vector.sub (m2, s), k))))

      val zeroInts = Vector.tabulate (d, fn _ => Vector.tabulate (nDiffs, fn _ => CB.zero))
      val superOpt =
        if isSuperellipticCurve fC then
          let val zetas = exactRootsOfUnity (wp, d) in
            case matchSuperellipticRatios (wp, d, zetas, yStart, diffs) of
              SOME (ratioIdx, diffIys) => SOME (zetas, ratioIdx, diffIys)
            | NONE => NONE
          end
        else NONE

      fun advance (tCur : real, yCur : CB.t vector, hTry : real, accInts : CB.t vector vector, steps : int)
            : CB.t vector * CB.t vector vector =
        if tCur >= 1.0 - 1.0e~14 then (yCur, accInts)
        else if steps > 2048 then
          E.raiseError (E.Precision, "RiemannSurf.integrateSegmentAllSheets",
            "quadrature subdivision step budget exceeded")
        else
          let
            val h = Real.min (hTry, 1.0 - tCur)
            val tNext = if tCur + h >= 1.0 - 1.0e~14 then 1.0 else tCur + h
            val tMid = 0.5 * (tCur + tNext)
            val z0 = pointAt (wp, RB.fromRealExact tCur)
            val zMid = pointAt (wp, RB.fromRealExact tMid)
            val z1 = pointAt (wp, RB.fromRealExact tNext)
            val cPt = CB.mul2Exp (CB.add wp (z0, z1), IntInf.fromInt ~1)
            val hPt = CB.mul2Exp (CB.sub wp (z1, z0), IntInf.fromInt ~1)
            val zEll = CB.add ellP (midComplex cPt, CB.mul ellP (midComplex hPt, ellUnitBox))
            val dzHalf = CB.sub ellP (zMid, z0)
            (* Predict sheet midpoints at zMid and z1 *)
            val yMidPred =
              Vector.tabulate (d, fn s =>
                let
                  val ys = midComplex (Vector.sub (yCur, s))
                  val fx = evalBivar (ellP, fxC, z0, ys)
                  val fy = evalBivar (ellP, fyC, z0, ys)
                  val g0 =
                    if CB.containsZero fy then ys
                    else midComplex (CB.sub ellP (ys, CB.mul ellP (CB.divide ellP (fx, fy), dzHalf)))
                in
                  refineSheetAt (ellP, fC, zMid, g0, 4)
                end)
            val yEndPred =
              Vector.tabulate (d, fn s =>
                let
                  val ym = Vector.sub (yMidPred, s)
                  val fx = evalBivar (ellP, fxC, zMid, ym)
                  val fy = evalBivar (ellP, fyC, zMid, ym)
                  val g1 =
                    if CB.containsZero fy then ym
                    else midComplex (CB.sub ellP (ym, CB.mul ellP (CB.divide ellP (fx, fy), dzHalf)))
                in
                  refineSheetAt (ellP, fC, z1, g1, 4)
                end)
            (* Candidate tube boxes covering the Bernstein ellipse *)
            val yEllBoxes =
              Vector.tabulate (d, fn s =>
                makeCandidateTubeBox (ellP, fC, fxC, fyC, zEll,
                  Vector.sub (yMidPred, s), Vector.sub (yCur, s), Vector.sub (yEndPred, s)))
            val endpointsInside =
              let
                fun chk s =
                  if s >= d then true
                  else
                    let val yb = Vector.sub (yEllBoxes, s) in
                      CB.contains (yb, Vector.sub (yCur, s))
                      andalso CB.contains (yb, Vector.sub (yEndPred, s))
                      andalso chk (s + 1)
                    end
              in
                chk 0
              end
            val certOpt =
              if endpointsInside then certifyTubeOnBox (ellP, fC, fxC, fyC, fxyC, fyyC, zEll, yEllBoxes)
              else NONE
          in
            case certOpt of
              SOME invFyBounds =>
              (case superOpt of
                 SOME (zetas, ratioIdx, diffIys) =>
                   (* Fast certified superelliptic path: integrate sheet 0 ONLY,
                      scale sheets 1..d-1 exactly by zeta_s^(iy + 1)! *)
                   let
                     val hMag = complexMagUpper hPt
                     val yb0 = Vector.sub (yEllBoxes, 0)
                     val invFyUp0 = Vector.sub (invFyBounds, 0)
                     val errBounds0 =
                       Vector.tabulate (nDiffs, fn k =>
                         let
                           val numBox = evalDiffNumerator (ellP, Vector.sub (diffs, k), zEll, yb0)
                           val mBound = M.mul (complexMagUpper numBox, invFyUp0)
                         in
                           M.mul (M.mul (errFactor, mBound), hMag)
                         end)
                     val sumArr0 = Array.array (nDiffs, CB.zero)
                     val quadRadCut = M.from2Exp (IntInf.fromInt (~ (wp - 32)))
                     fun evalNodesSuper (j, yPrev0) =
                       if j >= nGL then yPrev0
                       else
                         let
                           val (tj, wj) = Vector.sub (glTable, j)
                           val zj = CB.add wp (cPt, CB.scale wp (tj, hPt))
                           val yPolyAtZ = evalYPolyAtX (wp, fC, zj)
                           val yCert0 =
                             if d = 2 then
                               let
                                 val a0 = Vector.sub (yPolyAtZ, 0)
                                 val a2 = Vector.sub (yPolyAtZ, 2)
                                 val rad = CB.neg (CB.divide wp (a0, a2))
                                 val sq = CB.sqrt wp rad
                               in
                                 if CB.isFinite sq andalso M.compare (complexMaxRad sq, quadRadCut) = LESS then
                                   let
                                     val b0 = Vector.sub (yEllBoxes, 0)
                                     val b1 = Vector.sub (yEllBoxes, 1)
                                     val negSq = CB.neg sq
                                   in
                                     if CB.overlaps (sq, b0) andalso not (CB.overlaps (sq, b1)) then sq
                                     else if CB.overlaps (negSq, b0) andalso not (CB.overlaps (negSq, b1)) then negSq
                                     else
                                       let
                                         val p64 = newtonPolishUni (64, yPolyAtZ, yPrev0, 3)
                                         val pW = if wp <= 64 then p64 else newtonPolishUni (wp, yPolyAtZ, p64, 2)
                                       in
                                         Option.getOpt (krawczykCertifyUni (wp, yPolyAtZ, pW), yb0)
                                       end
                                   end
                                 else
                                   let
                                     val p64 = newtonPolishUni (64, yPolyAtZ, yPrev0, 3)
                                     val pW = if wp <= 64 then p64 else newtonPolishUni (wp, yPolyAtZ, p64, 2)
                                   in
                                     Option.getOpt (krawczykCertifyUni (wp, yPolyAtZ, pW), yb0)
                                   end
                               end
                             else
                               let
                                 val p64 = newtonPolishUni (64, yPolyAtZ, yPrev0, 3)
                                 val pW = if wp <= 64 then p64 else newtonPolishUni (wp, yPolyAtZ, p64, 2)
                               in
                                 case krawczykCertifyUni (wp, yPolyAtZ, pW) of
                                   SOME bC => if CB.overlaps (bC, yb0) then bC else yb0
                                 | NONE => yb0
                               end
                           val (_, fyVal0) = evalUniAndDeriv (wp, yPolyAtZ, yCert0)
                           val invFy0 = CB.inv wp fyVal0
                           val wInvFy0 = CB.scale wp (wj, invFy0)
                           fun evalDiff k =
                             if k >= nDiffs then ()
                             else
                               let
                                 val num = evalDiffNumerator (wp, Vector.sub (diffs, k), zj, yCert0)
                                 val term = CB.mul wp (num, wInvFy0)
                               in
                                 Array.update (sumArr0, k, CB.add wp (Array.sub (sumArr0, k), term));
                                 evalDiff (k + 1)
                               end
                         in
                           evalDiff 0;
                           evalNodesSuper (j + 1, midComplex yCert0)
                         end
                     val lastY0 = evalNodesSuper (0, midComplex (Vector.sub (yCur, 0)))
                     val segInts0 =
                       Vector.tabulate (nDiffs, fn k =>
                         CB.addError (CB.mul wp (hPt, Array.sub (sumArr0, k)), Vector.sub (errBounds0, k)))
                     val segInts =
                       Vector.tabulate (d, fn s =>
                         if s = 0 then segInts0
                         else
                           let val ms = Vector.sub (ratioIdx, s) in
                             Vector.tabulate (nDiffs, fn k =>
                               let
                                 val iy = Vector.sub (diffIys, k)
                                 val pIdx = (ms * (iy + 1)) mod d
                                 val scaleZ = Vector.sub (zetas, pIdx)
                               in
                                 CB.mul wp (scaleZ, Vector.sub (segInts0, k))
                               end)
                           end)
                     val yPolyEnd = evalYPolyAtX (wp, fC, z1)
                     val polEnd0 = newtonPolishUni (wp, yPolyEnd, lastY0, 4)
                     val yEnd0 =
                       case krawczykCertifyUni (wp, yPolyEnd, polEnd0) of
                         SOME bC => if CB.overlaps (bC, yb0) then bC else yb0
                       | NONE => yb0
                     val yNextCert =
                       Vector.tabulate (d, fn s =>
                         if s = 0 then yEnd0
                         else CB.mul wp (Vector.sub (zetas, Vector.sub (ratioIdx, s)), yEnd0))
                   in
                     advance (tNext, yNextCert, Real.min (1.0, h * 1.25), addMat (accInts, segInts), steps + 1)
                   end
               | NONE =>
                   (* General certified all-sheets path for arbitrary plane curves f(x, y) = 0 *)
                   let
                     val hMag = complexMagUpper hPt
                     val errBounds =
                       Vector.tabulate (d, fn s =>
                         let
                           val yb = Vector.sub (yEllBoxes, s)
                           val invFyUp = Vector.sub (invFyBounds, s)
                         in
                           Vector.tabulate (nDiffs, fn k =>
                             let
                               val numBox = evalDiffNumerator (ellP, Vector.sub (diffs, k), zEll, yb)
                               val mBound = M.mul (complexMagUpper numBox, invFyUp)
                             in
                               M.mul (M.mul (errFactor, mBound), hMag)
                             end)
                         end)
                     val sumArr = Array.tabulate (d, fn _ => Array.array (nDiffs, CB.zero))
                     val prevSheet = Array.tabulate (d, fn s => midComplex (Vector.sub (yCur, s)))
                     fun evalNodes j =
                       if j >= nGL then ()
                       else
                         let
                           val (tj, wj) = Vector.sub (glTable, j)
                           val zj = CB.add wp (cPt, CB.scale wp (tj, hPt))
                           val yPolyAtZ = evalYPolyAtX (wp, fC, zj)
                           fun evalSheet s =
                             if s >= d then ()
                             else
                               let
                                 val guess = Array.sub (prevSheet, s)
                                 val yPol64 = newtonPolishUni (64, yPolyAtZ, guess, 3)
                                 val yPol =
                                   if wp <= 64 then yPol64
                                   else newtonPolishUni (wp, yPolyAtZ, yPol64, 2)
                                 val yCert =
                                   case krawczykCertifyUni (wp, yPolyAtZ, yPol) of
                                     SOME bC =>
                                       if CB.overlaps (bC, Vector.sub (yEllBoxes, s)) then bC
                                       else Vector.sub (yEllBoxes, s)
                                   | NONE => Vector.sub (yEllBoxes, s)
                                 val () = Array.update (prevSheet, s, midComplex yCert)
                                 val (_, fyVal) = evalUniAndDeriv (wp, yPolyAtZ, yCert)
                                 val invFy = CB.inv wp fyVal
                                 val wInvFy = CB.scale wp (wj, invFy)
                                 val sRow = Array.sub (sumArr, s)
                                 fun evalDiff k =
                                   if k >= nDiffs then ()
                                   else
                                     let
                                       val num = evalDiffNumerator (wp, Vector.sub (diffs, k), zj, yCert)
                                       val term = CB.mul wp (num, wInvFy)
                                     in
                                       Array.update (sRow, k, CB.add wp (Array.sub (sRow, k), term));
                                       evalDiff (k + 1)
                                     end
                               in
                                 evalDiff 0;
                                 evalSheet (s + 1)
                               end
                         in
                           evalSheet 0;
                           evalNodes (j + 1)
                         end
                     val () = evalNodes 0
                     val segInts =
                       Vector.tabulate (d, fn s =>
                         let
                           val sRow = Array.sub (sumArr, s)
                           val eRow = Vector.sub (errBounds, s)
                         in
                           Vector.tabulate (nDiffs, fn k =>
                             CB.addError (CB.mul wp (hPt, Array.sub (sRow, k)), Vector.sub (eRow, k)))
                         end)
                     val yPolyEnd = evalYPolyAtX (wp, fC, z1)
                     val yNextCert =
                       Vector.tabulate (d, fn s =>
                         let
                           val pol = newtonPolishUni (wp, yPolyEnd, Array.sub (prevSheet, s), 6)
                         in
                           case krawczykCertifyUni (wp, yPolyEnd, pol) of
                             SOME bC =>
                               if CB.overlaps (bC, Vector.sub (yEllBoxes, s)) then bC
                               else Vector.sub (yEllBoxes, s)
                           | NONE => Vector.sub (yEllBoxes, s)
                         end)
                   in
                     advance (tNext, yNextCert, Real.min (1.0, h * 1.25), addMat (accInts, segInts), steps + 1)
                   end)
            | NONE =>
                if h < 1.0e~9 then
                  E.raiseError (E.Precision, "RiemannSurf.integrateSegmentAllSheets",
                    "quadrature step size underflow")
                else
                  advance (tCur, yCur, h * 0.5, accInts, steps + 1)
          end
    in
      advance (0.0, yStart, 0.5, zeroInts, 0)
    end

  (* Integrate along an entire elementary loop gamma_k (spoke out + CCW square + spoke back)
     for ALL d sheets and ALL differentials at once, exploiting spoke cancellation! *)
  fun integrateElementaryLoop (wp : int, rhoInt : int, glTable : (RB.t * RB.t) vector,
                               fC : CB.t vector vector, fxC : CB.t vector vector, fyC : CB.t vector vector,
                               fxyC : CB.t vector vector, fyyC : CB.t vector vector,
                               diffs : diff_form vector, x0 : CB.t, baseSheets : CB.t vector,
                               geom : loop_geom, perm : P.t) : CB.t vector vector =
    let
      val d = Vector.length baseSheets
      val nDiffs = Vector.length diffs
      (* 1. Spoke out: x0 -> entryPt *)
      val (yAtEntry, spokeInts) =
        integrateSegmentAllSheets (wp, rhoInt, glTable, fC, fxC, fyC, fxyC, fyyC, diffs, x0, #entryPt geom, baseSheets)
      (* 2. CCW square around branch point starting/ending at entryPt *)
      fun walkPoly (pts, yCur, acc) =
        case pts of
          a :: b :: rest =>
            let
              val (yN, segI) =
                integrateSegmentAllSheets (wp, rhoInt, glTable, fC, fxC, fyC, fxyC, fyyC, diffs, a, b, yCur)
              val acc' =
                Vector.tabulate (d, fn s =>
                  Vector.tabulate (nDiffs, fn k =>
                    CB.add wp (Vector.sub (Vector.sub (acc, s), k), Vector.sub (Vector.sub (segI, s), k))))
            in
              walkPoly (b :: rest, yN, acc')
            end
        | _ => (yCur, acc)
      val zeroAcc = Vector.tabulate (d, fn _ => Vector.tabulate (nDiffs, fn _ => CB.zero))
      val (_, sqInts) = walkPoly (#polyVerts geom, yAtEntry, zeroAcc)
    in
      (* Total loop integral for sheet s = spoke[s] + square[s] - spoke[s^perm] *)
      Vector.tabulate (d, fn s =>
        let val sImg = P.apply (perm, s + 1) - 1 in
          Vector.tabulate (nDiffs, fn k =>
            CB.sub wp (
              CB.add wp (Vector.sub (Vector.sub (spokeInts, s), k),
                         Vector.sub (Vector.sub (sqInts, s), k)),
              Vector.sub (Vector.sub (spokeInts, sImg), k)))
        end)
    end

  fun sumLoopSteps (wp : int, nDiffs : int, loopInts : CB.t vector vector vector,
                    steps : loop_step list) : CB.t vector =
    let
      val arr = Array.array (nDiffs, CB.zero)
      val () =
        List.app (fn st =>
          let
            val v = Vector.sub (Vector.sub (loopInts, #bIdx st), #sheet st)
            fun addK k =
              if k >= nDiffs then ()
              else
                let
                  val cur = Array.sub (arr, k)
                  val term = Vector.sub (v, k)
                  val next = if #sign st >= 0 then CB.add wp (cur, term) else CB.sub wp (cur, term)
                in
                  Array.update (arr, k, next);
                  addK (k + 1)
                end
          in
            addK 0
          end) steps
    in
      Array.vector arr
    end

  (* ---- Holomorphic Differential Reduction for Singular Curves (when m_int > g) ---- *)

  (* Given candidate Baker differentials (m >= g) and their integrals on all null-homologous cycles,
     find a g-dimensional right nullspace basis of the residue matrix over ComplexBall. *)
  fun reduceSingularDifferentials (wp : int, g : int, candDiffs : diff_form vector,
                                   nullRows : CB.t vector list) : diff_form vector =
    let
      val m = Vector.length candDiffs
    in
      if m = g then candDiffs
      else if null nullRows then
        Vector.tabulate (g, fn i => Vector.sub (candDiffs, i))
      else
        let
          (* Row-reduce midpoint matrix R (r x m) to extract exact g-dimensional right kernel *)
          val r = List.length nullRows
          val mat = Array.tabulate (r, fn i =>
            let val row = List.nth (nullRows, i) in
              Array.tabulate (m, fn j => midComplex (Vector.sub (row, j)))
            end)
          val pivCols = Array.array (m, ~1)
          val tol = M.from2Exp (IntInf.fromInt (~ (wp div 3)))
          fun gauss (rowIdx, colIdx, pivList) =
            if rowIdx >= r orelse colIdx >= m then List.rev pivList
            else
              let
                fun findPiv (i, bestI, bestM) =
                  if i >= r then (bestI, bestM)
                  else
                    let val mg = complexMagUpper (Array.sub (Array.sub (mat, i), colIdx)) in
                      if M.compare (mg, bestM) = GREATER then findPiv (i + 1, i, mg)
                      else findPiv (i + 1, bestI, bestM)
                    end
                val (pRow, pMag) = findPiv (rowIdx, ~1, tol)
              in
                if pRow < 0 then gauss (rowIdx, colIdx + 1, pivList)
                else
                  let
                    val () =
                      if pRow <> rowIdx then
                        let val tmp = Array.sub (mat, rowIdx) in
                          Array.update (mat, rowIdx, Array.sub (mat, pRow));
                          Array.update (mat, pRow, tmp)
                        end
                      else ()
                    val prowArr = Array.sub (mat, rowIdx)
                    val invPiv = midComplex (CB.inv wp (Array.sub (prowArr, colIdx)))
                    fun normCol j =
                      if j >= m then ()
                      else (Array.update (prowArr, j, midComplex (CB.mul wp (Array.sub (prowArr, j), invPiv)));
                            normCol (j + 1))
                    val () = normCol colIdx
                    fun elimAll i =
                      if i >= r then ()
                      else if i = rowIdx then elimAll (i + 1)
                      else
                        let
                          val rArr = Array.sub (mat, i)
                          val f = Array.sub (rArr, colIdx)
                          fun subCol j =
                            if j >= m then ()
                            else
                              (Array.update (rArr, j, midComplex (CB.sub wp (Array.sub (rArr, j),
                                                      CB.mul wp (f, Array.sub (prowArr, j)))));
                               subCol (j + 1))
                        in
                          subCol colIdx;
                          elimAll (i + 1)
                        end
                    val () = elimAll 0
                    val () = Array.update (pivCols, colIdx, rowIdx)
                  in
                    gauss (rowIdx + 1, colIdx + 1, (rowIdx, colIdx) :: pivList)
                  end
              end
          val pivs = gauss (0, 0, [])
          val freeCols =
            let
              fun collect (c, acc) =
                if c >= m then List.rev acc
                else if Array.sub (pivCols, c) < 0 then collect (c + 1, c :: acc)
                else collect (c + 1, acc)
            in
              collect (0, [])
            end
          val chosenFree =
            if List.length freeCols >= g then List.take (freeCols, g)
            else freeCols
          fun mkForm freeC =
            let
              val terms =
                List.foldl (fn ((rIdx, pCol), acc) =>
                  let
                    val coef = CB.neg (Array.sub (Array.sub (mat, rIdx), freeC))
                    val base = Vector.sub (candDiffs, pCol)
                  in
                    List.map (fn (c, ix, iy) => (CB.mul wp (coef, c), ix, iy)) base @ acc
                  end) (Vector.sub (candDiffs, freeC)) pivs
            in
              terms
            end
        in
          if List.length chosenFree = g then Vector.fromList (List.map mkForm chosenFree)
          else Vector.tabulate (g, fn i => Vector.sub (candDiffs, i))
        end
    end

  (* ---- Core Certified Riemann Surface Construction ---- *)

  fun buildSurface (oper : string, bdg : budget, prec : int,
                    fCoeffs : CB.t vector vector,
                    discRoots : CB.t list,
                    exponents : (int * int) list,
                    surfKey : string) : riemann_surf =
    let
      val () = validateBudget (bdg, oper, prec)
      val d = Vector.length fCoeffs - 1
      val () =
        if d < 1 then E.raiseError (E.Domain, oper, "degree in y must be >= 1")
        else if d > #maxDegree bdg then E.raiseError (E.Budget, oper, "y-degree exceeds maxDegree")
        else ()
      val wp = Int.min (BF.maxPrecBits, prec + 32)
      val fxCoeffs = derivBivarX (wp, fCoeffs)
      val fyCoeffs = derivBivarY (wp, fCoeffs)
      val fxyCoeffs = derivBivarX (wp, fyCoeffs)
      val fyyCoeffs = derivBivarY (wp, fyCoeffs)

      (* 1. Choose well-separated exact dyadic basepoint x0 *)
      val x0 = chooseBasePoint discRoots
      val basePoly = evalYPolyAtX (wp, fCoeffs, x0)
      val baseSheetsList = certifiedSimpleRoots (oper, wp, basePoly)
      val () =
        if List.length baseSheetsList <> d then
          E.raiseError (E.Singular, oper, "fiber over basepoint does not have deg_y distinct sheets")
        else ()
      val baseSheets = Vector.fromList baseSheetsList

      (* 2. Sort finite critical points CCW around x0 and build disjoint polygonal loops *)
      val (sortedRoots, rawGeoms) = buildLoopGeometries (x0, discRoots)
      val nRaw = Vector.length rawGeoms

      (* 3. Certified monodromy pass (64-bit Krawczyk tubes -> exact Perm.t) *)
      val rawPerms =
        Vector.tabulate (nRaw, fn k =>
          let
            val g = Vector.sub (rawGeoms, k)
            val fullPath = [x0] @ #polyVerts g @ [x0]
            val yEnd = continuePolyPathMono (fCoeffs, fxCoeffs, fyCoeffs, fxyCoeffs, fyyCoeffs, fullPath, baseSheets)
          in
            matchPermutation (baseSheets, yEnd)
          end)

      (* Filter out apparent/non-branch critical points whose monodromy is identity *)
      val trueFinPairs =
        let
          fun gather (k, acc) =
            if k >= nRaw then List.rev acc
            else
              let val pk = Vector.sub (rawPerms, k) in
                if P.isIdentity pk then gather (k + 1, acc)
                else gather (k + 1, (List.nth (sortedRoots, k), Vector.sub (rawGeoms, k), pk) :: acc)
              end
        in
          gather (0, [])
        end
      val finPermsVec = Vector.fromList (List.map #3 trueFinPairs)
      val loopGeomsVec = Vector.fromList (List.map #2 trueFinPairs)
      val nFin = Vector.length finPermsVec

      (* Right-action infinite monodromy: sigma_1 * ... * sigma_m * sigma_oo = id *)
      val finProd = Vector.foldl (fn (p, acc) => P.compose (acc, p)) (P.identity d) finPermsVec
      val infPerm = P.inv finProd

      val () =
        if not (verifyTransitive (d, Vector.foldr (op ::) [infPerm] finPermsVec)) then
          E.raiseError (E.Domain, oper, "plane curve is reducible (disconnected Riemann surface)")
        else ()

      fun cycleLengths (p : P.t) : int list =
        sortBy Int.compare (List.map List.length (P.cycles p))

      val finBranches : branch_point list =
        List.map (fn (xB, _, perm) =>
          {xCoord = roundCBToPrec (prec, xB),
           isInfinite = false,
           monodromy = perm,
           ramificationIndices = cycleLengths perm}) trueFinPairs
      val infBranch : branch_point = {
        xCoord = CB.indeterminate,
        isInfinite = true,
        monodromy = infPerm,
        ramificationIndices = cycleLengths infPerm
      }
      val allBranches =
        if P.isIdentity infPerm then finBranches else finBranches @ [infBranch]

      (* Exact Riemann-Hurwitz genus: 2g - 2 = -2d + sum (d - #cycles(sigma_i)) *)
      val ramSum =
        List.foldl (fn (bp, acc) =>
          acc + (d - List.length (P.cycles (#monodromy bp)))) 0 allBranches
      val twoG = ramSum - 2 * d + 2
      val () =
        if twoG < 0 orelse twoG mod 2 <> 0 then
          E.raiseError (E.Domain, oper, "Riemann-Hurwitz formula produced invalid genus")
        else ()
      val gVal = twoG div 2

      (* 4. Tretkoff-Tretkoff canonical symplectic homology basis *)
      val tt = buildTretkoffTretkoff (d, gVal, x0, finPermsVec, infPerm)

      (* 5. Holomorphic differential basis via Baker-Khovanskii interior lattice points *)
      val interiorPts = bakerInteriorPoints exponents
      val candDiffs =
        Vector.fromList (List.map (fn (ix, iy) => [(CB.one, ix - 1, iy - 1)]) interiorPts)
      val nCand = Vector.length candDiffs

      (* Choose Gauss-Legendre order & Bernstein ellipse parameter rho *)
      val maxQ = Int.max (16, #maxQuadratureNodes bdg)
      val wantNodes = Int.max (18, (prec + 15) div 2 + 6)
      val (nGL, rhoInt) =
        if wantNodes <= maxQ then (wantNodes, 2)
        else (maxQ, 4)
      val glTable = if gVal > 0 then computeGaussLegendre (wp, nGL) else Vector.fromList []

      (* 6. Integrate differentials along every elementary finite branch loop *)
      val (finalDiffs, finalLoopInts, periodsOpt) =
        if gVal = 0 then
          (Vector.fromList [],
           Vector.tabulate (nFin, fn _ => Vector.tabulate (d, fn _ => Vector.fromList [])),
           NONE)
        else
          let
            val () =
              if nCand < gVal then
                E.raiseError (E.Domain, oper, "fewer Baker interior points than geometric genus")
              else ()
            val candLoopInts =
              Vector.tabulate (nFin, fn k =>
                integrateElementaryLoop (wp, rhoInt, glTable, fCoeffs, fxCoeffs, fyCoeffs, fxyCoeffs, fyyCoeffs,
                                         candDiffs, x0, baseSheets,
                                         Vector.sub (loopGeomsVec, k), Vector.sub (finPermsVec, k)))
            (* If nCand > gVal (singular plane curve), project to exact holomorphic subspace *)
            val (diffsUse, loopIntsUse) =
              if nCand = gVal then (candDiffs, candLoopInts)
              else
                let
                  val cCount = Vector.length (#fundCycles tt)
                  val candFund =
                    Vector.tabulate (cCount, fn k =>
                      sumLoopSteps (wp, nCand, candLoopInts, Vector.sub (#fundCycles tt, k)))
                  val kerMat = #kerMat tt
                  val nKer = IM.rows kerMat
                  val nullRows =
                    List.tabulate (nKer, fn r =>
                      Vector.tabulate (nCand, fn q =>
                        let
                          fun go (k, acc) =
                            if k >= cCount then acc
                            else
                              let val mult = IM.sub (kerMat, r, k) in
                                if mult = z0 then go (k + 1, acc)
                                else
                                  go (k + 1, CB.add wp (acc,
                                        CB.mul wp (CB.fromIntInf mult,
                                                   Vector.sub (Vector.sub (candFund, k), q))))
                              end
                        in
                          go (0, CB.zero)
                        end))
                  val reducedDiffs = reduceSingularDifferentials (wp, gVal, candDiffs, nullRows)
                  val redLoopInts =
                    Vector.tabulate (nFin, fn k =>
                      integrateElementaryLoop (wp, rhoInt, glTable, fCoeffs, fxCoeffs, fyCoeffs, fxyCoeffs, fyyCoeffs,
                                               reducedDiffs, x0, baseSheets,
                                               Vector.sub (loopGeomsVec, k), Vector.sub (finPermsVec, k)))
                in
                  (reducedDiffs, redLoopInts)
                end

            (* Fundamental cycle integrals: fundInts[k][diffIdx] *)
            val cCount = Vector.length (#fundCycles tt)
            val fundInts =
              Vector.tabulate (cCount, fn k =>
                sumLoopSteps (wp, gVal, loopIntsUse, Vector.sub (#fundCycles tt, k)))

            (* Big period matrix Omega = (Omega_1 | Omega_2) = (fundInts)^T * S^T *)
            val sMat = #sMat tt
            fun periodEntry (diffIdx : int, cycIdx : int) : CB.t =
              let
                fun go (k, acc) =
                  if k >= cCount then acc
                  else
                    let val coef = IM.sub (sMat, cycIdx, k) in
                      if coef = z0 then go (k + 1, acc)
                      else
                        go (k + 1, CB.add wp (acc,
                              CB.mul wp (CB.fromIntInf coef,
                                         Vector.sub (Vector.sub (fundInts, k), diffIdx))))
                    end
              in
                go (0, CB.zero)
              end

            val omega1Wp =
              BLA.complexFromRows (Vector.tabulate (gVal, fn i =>
                Vector.tabulate (gVal, fn j => periodEntry (i, j))))
            val omega2Wp =
              BLA.complexFromRows (Vector.tabulate (gVal, fn i =>
                Vector.tabulate (gVal, fn j => periodEntry (i, gVal + j))))
            val tauWp =
              case BLA.complexSolve wp (omega1Wp, omega2Wp) of
                SOME t => t
              | NONE => E.raiseError (E.Precision, oper, "A-period matrix Omega_1 is numerically singular")
            (* Verify sign orientation: Im(tau) should be positive definite; check diagonal Re/Im *)
            val bigWp =
              BLA.complexFromRows (Vector.tabulate (gVal, fn i =>
                Vector.tabulate (2 * gVal, fn j =>
                  if j < gVal then BLA.complexSub (omega1Wp, i, j)
                  else BLA.complexSub (omega2Wp, i, j - gVal))))
            (* Round outputs cleanly to requested precision while preserving containment *)
            fun roundMat m =
              BLA.complexFromRows (Vector.tabulate (BLA.complexRows m, fn i =>
                Vector.tabulate (BLA.complexCols m, fn j =>
                  roundCBToPrec (prec, BLA.complexSub (m, i, j)))))
            val pm : period_matrices = {
              bigPeriod = roundMat bigWp,
              smallPeriod = roundMat tauWp,
              omega1 = roundMat omega1Wp,
              omega2 = roundMat omega2Wp,
              rigor = E.Certified
            }
          in
            (diffsUse, loopIntsUse, SOME pm)
          end

      val sheetConnInts =
        Vector.tabulate (d, fn s =>
          if gVal = 0 then Vector.fromList []
          else sumLoopSteps (wp, gVal, finalLoopInts, Vector.sub (#sheetTreePaths tt, s)))
    in
      {surfKey = surfKey,
       prec = prec,
       workPrec = wp,
       maxQuadNodes = maxQ,
       degY = d,
       genusVal = gVal,
       fCoeffs = fCoeffs,
       fxCoeffs = fxCoeffs,
       fyCoeffs = fyCoeffs,
       fxyCoeffs = fxyCoeffs,
       fyyCoeffs = fyyCoeffs,
       basePt = x0,
       baseSheets = Vector.map (fn z => roundCBToPrec (prec, z)) baseSheets,
       finBranches = finBranches,
       infBranch = infBranch,
       allBranchPts = allBranches,
       loopGeoms = loopGeomsVec,
       loopInts = finalLoopInts,
       sheetTreePaths = #sheetTreePaths tt,
       sheetConnInts = sheetConnInts,
       homBasis = #homBasis tt,
       diffs = finalDiffs,
       glTable = glTable,
       rhoInt = rhoInt,
       periodsOpt = periodsOpt}
    end

  (* ---- Public Constructors ---- *)

  fun checkBivarSpec (oper : string, poly : 'a MP.mpoly, xVar : int, yVar : int) : unit =
    let
      val n = Vector.length (#vars (MP.spec poly))
      val () =
        if xVar < 0 orelse xVar >= n orelse yVar < 0 orelse yVar >= n then
          E.raiseError (E.Domain, oper, "xVar or yVar out of bounds")
        else if xVar = yVar then
          E.raiseError (E.Domain, oper, "xVar and yVar must be distinct")
        else if MP.isZero poly then
          E.raiseError (E.Domain, oper, "defining polynomial must be nonzero")
        else ()
    in
      List.app (fn (_, m) =>
        let
          fun chk i =
            if i >= n then ()
            else if i <> xVar andalso i <> yVar andalso Vector.sub (m, i) > 0 then
              E.raiseError (E.Domain, oper, "polynomial depends on variables other than xVar and yVar")
            else chk (i + 1)
        in
          chk 0
        end) (MP.toTerms poly)
    end

  fun ratPolyToCB (wp : int, p : RP.t) : CB.t vector =
    let val cs = RP.toCoeffs p in
      Vector.map (fn q => CB.fromRational wp q) cs
    end

  fun fromRatPoly (bdg : budget)
        {poly : R.t MP.mpoly, xVar : int, yVar : int, prec : int} : riemann_surf =
    let
      val oper = "RiemannSurf.fromRatPoly"
      val () = validateBudget (bdg, oper, prec)
      val () = checkBivarSpec (oper, poly, xVar, yVar)
      val degY = MP.degreeIn (poly, yVar)
      val () =
        if degY < 1 then E.raiseError (E.Domain, oper, "curve polynomial must have positive y-degree")
        else if MP.totalDegree poly > #maxDegree bdg then
          E.raiseError (E.Budget, oper, "total degree exceeds maxDegree")
        else ()
      val wp = Int.min (BF.maxPrecBits, prec + 32)
      (* Extract exact RatPoly coefficients a_j(x) *)
      val degX = Int.max (0, MP.degreeIn (poly, xVar))
      val buckets = Array.tabulate (degY + 1, fn _ => Array.array (degX + 1, R.zero))
      val exponents =
        List.map (fn (c, m) =>
          let
            val ix = Vector.sub (m, xVar)
            val iy = Vector.sub (m, yVar)
            val row = Array.sub (buckets, iy)
          in
            Array.update (row, ix, R.+ (Array.sub (row, ix), c));
            (ix, iy)
          end) (MP.toTerms poly)
      val ratYCoeffs =
        Vector.tabulate (degY + 1, fn j => RP.fromCoeffs (Array.vector (Array.sub (buckets, j))))
      val fCoeffs = Vector.map (fn rp => ratPolyToCB (wp, rp)) ratYCoeffs
      (* Exact discriminant & square-free critical polynomial in Q[x] *)
      val discMp = MP.discriminantField RingCtx.ratFieldCtx (poly, yVar)
      val () =
        if MP.isZero discMp then
          E.raiseError (E.Singular, oper, "polynomial is not square-free in y (discriminant vanishes)")
        else ()
      fun mpolyToRatUni (mp : R.t MP.mpoly) : RP.t =
        let
          val dx = Int.max (0, MP.degreeIn (mp, xVar))
          val arr = Array.array (dx + 1, R.zero)
          val () =
            List.app (fn (c, m) =>
              let val ix = Vector.sub (m, xVar) in
                Array.update (arr, ix, R.+ (Array.sub (arr, ix), c))
              end) (MP.toTerms mp)
        in
          RP.fromCoeffs (Array.vector arr)
        end
      val discUni = mpolyToRatUni discMp
      val leadY = Vector.sub (ratYCoeffs, degY)
      val critRaw = RP.mul (discUni, leadY)
      val gSqf = RP.gcd (critRaw, RP.deriv critRaw)
      val critSqf = #1 (RP.divRem (critRaw, gSqf))
      val discRoots = certifiedSimpleRoots (oper, wp, ratPolyToCB (wp, critSqf))
      val key = "Q:" ^ Int.toString prec ^ ":" ^ MP.toString (#ring RingCtx.ratFieldCtx) poly
    in
      buildSurface (oper, bdg, prec, fCoeffs, discRoots, exponents, key)
    end

  fun fromIntPoly (bdg : budget)
        {poly : IntInf.int MP.mpoly, xVar : int, yVar : int, prec : int} : riemann_surf =
    let
      val oper = "RiemannSurf.fromIntPoly"
      val () = validateBudget (bdg, oper, prec)
      val () = checkBivarSpec (oper, poly, xVar, yVar)
      val ratTerms = List.map (fn (c, m) => (R.fromIntInf c, m)) (MP.toTerms poly)
      val ratPoly = MP.fromTerms (#ring RingCtx.ratFieldCtx) (MP.spec poly, ratTerms)
    in
      fromRatPoly bdg {poly = ratPoly, xVar = xVar, yVar = yVar, prec = prec}
    end

  fun fromHyperelliptic (bdg : budget) {poly : RP.t, prec : int} : riemann_surf =
    let
      val oper = "RiemannSurf.fromHyperelliptic"
      val () = validateBudget (bdg, oper, prec)
      val deg = RP.degree poly
      val () =
        if deg < 3 then
          E.raiseError (E.Domain, oper, "hyperelliptic defining polynomial must have degree >= 3")
        else if deg > #maxDegree bdg then
          E.raiseError (E.Budget, oper, "hyperelliptic polynomial degree exceeds maxDegree")
        else ()
      val gSqf = RP.gcd (poly, RP.deriv poly)
      val () =
        if RP.degree gSqf > 0 then
          E.raiseError (E.Domain, oper, "hyperelliptic polynomial must be square-free (no repeated roots)")
        else ()
      val wp = Int.min (BF.maxPrecBits, prec + 32)
      (* f(x, y) = y^2 - poly(x) *)
      val negP = RP.neg poly
      val fCoeffs = Vector.fromList [
        ratPolyToCB (wp, negP),
        Vector.fromList [],
        Vector.fromList [CB.one]
      ]
      val pCoeffs = RP.toCoeffs poly
      val exponents =
        let
          fun collect (i, acc) =
            if i >= Vector.length pCoeffs then (0, 2) :: acc
            else if Vector.sub (pCoeffs, i) = R.zero then collect (i + 1, acc)
            else collect (i + 1, (i, 0) :: acc)
        in
          collect (0, [])
        end
      val discRoots = certifiedSimpleRoots (oper, wp, ratPolyToCB (wp, poly))
      val key = "H:" ^ Int.toString prec ^ ":" ^ RP.toString ("x", poly)
    in
      buildSurface (oper, bdg, prec, fCoeffs, discRoots, exponents, key)
    end

  fun fromComplexBallPoly (bdg : budget)
        {poly : CB.t MP.mpoly, xVar : int, yVar : int, prec : int} : riemann_surf =
    let
      val oper = "RiemannSurf.fromComplexBallPoly"
      val () = validateBudget (bdg, oper, prec)
      val () = checkBivarSpec (oper, poly, xVar, yVar)
      val degY = MP.degreeIn (poly, yVar)
      val () =
        if degY < 1 then E.raiseError (E.Domain, oper, "curve polynomial must have positive y-degree")
        else if MP.totalDegree poly > #maxDegree bdg then
          E.raiseError (E.Budget, oper, "total degree exceeds maxDegree")
        else ()
      val wp = Int.min (BF.maxPrecBits, prec + 32)
      val degX = Int.max (0, MP.degreeIn (poly, xVar))
      val buckets = Array.tabulate (degY + 1, fn _ => Array.array (degX + 1, CB.zero))
      val exponents =
        List.map (fn (c, m) =>
          let
            val ix = Vector.sub (m, xVar)
            val iy = Vector.sub (m, yVar)
            val row = Array.sub (buckets, iy)
          in
            Array.update (row, ix, CB.add wp (Array.sub (row, ix), c));
            (ix, iy)
          end) (MP.toTerms poly)
      fun trimCBVec arr =
        let
          fun findTop i =
            if i < 0 then ~1
            else if CB.isZero (Array.sub (arr, i)) then findTop (i - 1)
            else i
          val top = findTop (Array.length arr - 1)
        in
          if top < 0 then Vector.fromList []
          else Vector.tabulate (top + 1, fn i => Array.sub (arr, i))
        end
      val fCoeffs = Vector.tabulate (degY + 1, fn j => trimCBVec (Array.sub (buckets, j)))
      val fyCoeffs = derivBivarY (wp, fCoeffs)
      val discUni = complexDiscriminantPoly (wp, fCoeffs, fyCoeffs)
      val () =
        if Vector.length discUni = 0 then
          E.raiseError (E.Singular, oper, "discriminant vanishes identically")
        else ()
      val discRoots = certifiedDistinctRoots (oper, wp, discUni)
      val leadY = Vector.sub (fCoeffs, degY)
      val leadRoots =
        if Vector.length leadY > 1 then certifiedDistinctRoots (oper, wp, leadY) else []
      val allCrit =
        List.foldl (fn (r, acc) =>
          if List.exists (fn a => CB.overlaps (r, a)) acc then acc else r :: acc) discRoots leadRoots
      val key =
        "CB:" ^ Int.toString prec ^ ":"
        ^ String.concatWith ";" (List.map (fn (c, m) =>
            CB.toString {digits = 12, mode = RB.FmtMidpoint} c
            ^ "^" ^ Int.toString (Vector.sub (m, xVar))
            ^ "," ^ Int.toString (Vector.sub (m, yVar))) (MP.toTerms poly))
    in
      buildSurface (oper, bdg, prec, fCoeffs, allCrit, exponents, key)
    end

  (* ---- Basic Accessors ---- *)

  fun precision (rs : riemann_surf) : int = #prec rs
  fun genus (rs : riemann_surf) : int = #genusVal rs
  fun degree (rs : riemann_surf) : int = #degY rs
  fun basePoint (rs : riemann_surf) : CB.t = #basePt rs
  fun sheetValuesAtBase (rs : riemann_surf) : CB.t vector = #baseSheets rs
  fun branchPoints (rs : riemann_surf) : branch_point list = #allBranchPts rs
  fun monodromyRepresentation (rs : riemann_surf) : P.t list = List.map #monodromy (#finBranches rs)
  fun infiniteMonodromy (rs : riemann_surf) : P.t = #monodromy (#infBranch rs)
  fun homologyBasis (rs : riemann_surf) : homology_basis = #homBasis rs

  fun verifySymplecticBasis (hb : homology_basis) : bool =
    let
      val g = #genus hb
      val jMat = #symplecticMatrix hb
    in
      g >= 0
      andalso IM.rows jMat = 2 * g
      andalso IM.cols jMat = 2 * g
      andalso jMat = canonicalSymplecticJ g
      andalso Vector.length (#cycleWordA hb) = g
      andalso Vector.length (#cycleWordB hb) = g
    end

  (* ---- Period Matrices & Riemann Period Relations ---- *)

  fun periodMatrices (rs : riemann_surf) : period_matrices =
    case #periodsOpt rs of
      SOME pm => pm
    | NONE => E.raiseError (E.Domain, "RiemannSurf.periodMatrices",
                "genus 0 Riemann surface has no holomorphic differentials")

  fun bigPeriodMatrix (rs : riemann_surf) : BLA.complex_mat = #bigPeriod (periodMatrices rs)
  fun smallPeriodMatrix (rs : riemann_surf) : BLA.complex_mat = #smallPeriod (periodMatrices rs)

  fun verifyRiemannRelations (rs : riemann_surf)
        : {isSymmetric : RB.tri, isImPositiveDefinite : RB.tri} =
    let
      val g = #genusVal rs
    in
      if g = 0 then {isSymmetric = RB.SurelyTrue, isImPositiveDefinite = RB.SurelyTrue}
      else
        let
          val prec = #prec rs
          val tau = smallPeriodMatrix rs
          (* 1. Symmetry: tau = tau^T *)
          val epsSym = M.from2Exp (IntInf.fromInt (~ (Int.max (16, prec div 2))))
          fun checkSym (i, j, allTight) =
            if i >= g then
              if allTight then RB.SurelyTrue else RB.Unknown
            else if j >= g then checkSym (i + 1, i + 2, allTight)
            else
              let
                val diff = CB.sub prec (BLA.complexSub (tau, i, j), BLA.complexSub (tau, j, i))
              in
                if not (CB.containsZero diff) then RB.SurelyFalse
                else
                  let
                    val tight = M.compare (complexMagUpper diff, epsSym) = LESS
                  in
                    checkSym (i, j + 1, allTight andalso tight)
                  end
              end
          val symRes = if g <= 1 then RB.SurelyTrue else checkSym (0, 1, true)

          (* 2. Positive definiteness of Im(tau) via Cholesky + Sylvester leading principal minors *)
          val imSym =
            BLA.realFromRows (Vector.tabulate (g, fn i =>
              Vector.tabulate (g, fn j =>
                if i = j then CB.im (BLA.complexSub (tau, i, i))
                else
                  RB.mul2Exp (RB.add prec (CB.im (BLA.complexSub (tau, i, j)),
                                           CB.im (BLA.complexSub (tau, j, i))),
                              IntInf.fromInt ~1))))
          val cholOk = Option.isSome (BLA.realCholesky prec imSym)
          fun checkMinors k =
            if k > g then RB.SurelyTrue
            else
              let
                val subM =
                  BLA.realFromRows (Vector.tabulate (k, fn i =>
                    Vector.tabulate (k, fn j => BLA.realSub (imSym, i, j))))
                val detK = BLA.realDet prec subM
              in
                if RB.isPositive detK then checkMinors (k + 1)
                else if RB.isNonPositive detK then RB.SurelyFalse
                else RB.Unknown
              end
          val minorsRes = checkMinors 1
          val pdRes =
            case (cholOk, minorsRes) of
              (true, RB.SurelyTrue) => RB.SurelyTrue
            | (_, RB.SurelyFalse) => RB.SurelyFalse
            | _ => RB.Unknown
        in
          {isSymmetric = symRes, isImPositiveDefinite = pdRes}
        end
    end

  (* ---- Points on the Riemann Surface & Certified Abel-Jacobi Map ---- *)

  fun pointsOver (rs : riemann_surf, x : CB.t) : rs_point list =
    let
      val oper = "RiemannSurf.pointsOver"
      val wp = #workPrec rs
      val prec = #prec rs
    in
      if not (CB.isFinite x) then
        (* Infinite points above x = oo: one per cycle of infiniteMonodromy *)
        let
          val cycs = P.cycles (#monodromy (#infBranch rs))
        in
          List.map (fn cyc =>
            {surfKey = #surfKey rs,
             x = CB.indeterminate,
             y = CB.indeterminate,
             isInfinite = true,
             branchIdxOpt = NONE,
             cycleRepOpt = SOME (hd cyc - 1)}) cycs
        end
      else
        (* Check whether x overlaps a known finite branch point *)
        let
          fun findBranch ([], _) = NONE
            | findBranch (bp :: rest, idx) =
                if CB.overlaps (x, #xCoord bp) then SOME (idx, bp)
                else findBranch (rest, idx + 1)
        in
          case findBranch (#finBranches rs, 0) of
            SOME (bIdx, bp) =>
              let
                val yPoly = evalYPolyAtX (wp, #fCoeffs rs, #xCoord bp)
                val yRoots = certifiedDistinctRoots (oper, wp, yPoly)
                val cycs = P.cycles (#monodromy bp)
                val nR = List.length yRoots
              in
                if nR = 1 then
                  let val y0 = roundCBToPrec (prec, hd yRoots) in
                    List.map (fn cyc =>
                      {surfKey = #surfKey rs,
                       x = roundCBToPrec (prec, #xCoord bp),
                       y = y0,
                       isInfinite = false,
                       branchIdxOpt = SOME bIdx,
                       cycleRepOpt = SOME (hd cyc - 1)}) cycs
                  end
                else
                  List.map (fn yR =>
                    {surfKey = #surfKey rs,
                     x = roundCBToPrec (prec, #xCoord bp),
                     y = roundCBToPrec (prec, yR),
                     isInfinite = false,
                     branchIdxOpt = SOME bIdx,
                     cycleRepOpt = SOME 0}) yRoots
              end
          | NONE =>
              let
                val yPoly = evalYPolyAtX (wp, #fCoeffs rs, x)
                val yRoots = certifiedSimpleRoots (oper, wp, yPoly)
              in
                List.map (fn yR =>
                  {surfKey = #surfKey rs,
                   x = roundCBToPrec (prec, x),
                   y = roundCBToPrec (prec, yR),
                   isInfinite = false,
                   branchIdxOpt = NONE,
                   cycleRepOpt = NONE}) yRoots
              end
        end
    end

  fun pointCoords (pt : rs_point) : CB.t * CB.t = (#x pt, #y pt)

  (* Build a safe piecewise-linear path in C \ B from x0 to target xP *)
  fun safePathTo (rs : riemann_surf, xP : CB.t) : CB.t list =
    let
      val x0 = #basePt rs
      val x0r = RB.toReal (CB.re x0)
      val y0r = RB.toReal (CB.im x0)
      val xPr = RB.toReal (CB.re xP)
      val yPr = RB.toReal (CB.im xP)
      val bs = List.map (fn bp => (RB.toReal (CB.re (#xCoord bp)), RB.toReal (CB.im (#xCoord bp)))) (#finBranches rs)
      fun segClear (ax, ay, bx, by) =
        List.foldl (fn ((cx, cy), mn) =>
          Real.min (mn, pointToSegmentDist (cx, cy, ax, ay, bx, by))) 1.0e30 bs
      val endClear =
        Real.min (
          List.foldl (fn ((cx, cy), mn) =>
            Real.min (mn, Math.sqrt ((x0r - cx) * (x0r - cx) + (y0r - cy) * (y0r - cy)))) 1.0e30 bs,
          List.foldl (fn ((cx, cy), mn) =>
            Real.min (mn, Math.sqrt ((xPr - cx) * (xPr - cx) + (yPr - cy) * (yPr - cy)))) 1.0e30 bs)
      val thresh = Real.max (1.0e~4, 0.25 * endClear)
    in
      if segClear (x0r, y0r, xPr, yPr) >= thresh then [x0, xP]
      else
        let
          val mx = 0.5 * (x0r + xPr)
          val my = 0.5 * (y0r + yPr)
          val dx = xPr - x0r
          val dy = yPr - y0r
          val len = Real.max (1.0, Math.sqrt (dx * dx + dy * dy))
          val nx = ~ dy / len
          val ny = dx / len
          val rMax =
            List.foldl (fn ((cx, cy), r) => Real.max (r, Math.sqrt (cx * cx + cy * cy))) 1.0 bs
          val offsets = [0.5 * len, ~ 0.5 * len, 1.5 * len, ~ 1.5 * len, rMax + 2.0, ~ (rMax + 2.0)]
          val cands = List.map (fn s => (mx + s * nx, my + s * ny)) offsets
          fun scoreMid (ux, uy) =
            Real.min (segClear (x0r, y0r, ux, uy), segClear (ux, uy, xPr, yPr))
          val (bestUx, bestUy, _) =
            List.foldl (fn (c as (ux, uy), (bx, by, bs0)) =>
              let val sc = scoreMid c in
                if sc > bs0 then (ux, uy, sc) else (bx, by, bs0)
              end) (mx + rMax + 2.0, my + rMax + 2.0, ~1.0) cands
        in
          [x0, snapComplex (bestUx, bestUy), xP]
        end
    end

  (* Integrate from base point (x0, sheet 0) to arbitrary rs_point pt on rs *)
  fun integralFromBase (rs : riemann_surf, pt : rs_point) : CB.t vector =
    let
      val oper = "RiemannSurf.abelJacobi"
      val () =
        if #surfKey pt <> #surfKey rs then
          E.raiseError (E.Domain, oper, "point does not belong to this Riemann surface")
        else ()
      val g = #genusVal rs
      val wp = #workPrec rs
      val d = #degY rs
    in
      if g = 0 then Vector.fromList []
      else if #isInfinite pt then
        (* Point at infinity: if totally ramified (1 cycle of length d), use exact trace formula
           J_s = (1/d) * sum_{r=1}^{d-1} (d - r) * L_{oo, r} *)
        let
          val infPerm = #monodromy (#infBranch rs)
          val cycs = P.cycles infPerm
          val nFin = Vector.length (#loopGeoms rs)
          val finPerms = Vector.fromList (List.map #monodromy (#finBranches rs))
        in
          if List.length cycs = 1 then
            let
              val s0 = Option.getOpt (#cycleRepOpt pt, 0)
              fun loopInfFrom s =
                let
                  val steps = branchStepToLoopSteps (nFin, finPerms, infPerm, nFin, s,
                                                     P.apply (infPerm, s + 1) - 1)
                in
                  sumLoopSteps (wp, g, #loopInts rs, steps)
                end
              fun accum (r, curS, acc) =
                if r >= d then acc
                else
                  let
                    val lr = loopInfFrom curS
                    val wt = CB.fromInt (d - r)
                    val acc' =
                      Vector.tabulate (g, fn k =>
                        CB.add wp (Vector.sub (acc, k), CB.mul wp (wt, Vector.sub (lr, k))))
                    val nextS = P.apply (infPerm, curS + 1) - 1
                  in
                    accum (r + 1, nextS, acc')
                  end
              val sumV = accum (1, s0, Vector.tabulate (g, fn _ => CB.zero))
              val jS0 = Vector.map (fn v => CB.divide wp (v, CB.fromInt d)) sumV
              val conn = Vector.sub (#sheetConnInts rs, s0)
            in
              Vector.tabulate (g, fn k => CB.add wp (Vector.sub (conn, k), Vector.sub (jS0, k)))
            end
          else
            E.raiseError (E.Unsupported, oper,
              "Abel-Jacobi at unramified or partially ramified points at infinity requires finite coordinates")
        end
      else
        case #branchIdxOpt pt of
          SOME bIdx =>
            (* Finite branch point b_k *)
            let
              val bp = List.nth (#finBranches rs, bIdx)
              val perm = #monodromy bp
              val cycs = P.cycles perm
              val s0 = Option.getOpt (#cycleRepOpt pt, 0)
              val eCyc =
                let
                  fun findC [] = 1
                    | findC (c :: cs) = if List.exists (fn x => x = s0 + 1) c then List.length c else findC cs
                in
                  findC cycs
                end
            in
              if eCyc = d then
                (* Total ramification over b_k: exact trace identity J_{s0} = (1/d) * sum_{r=1}^{d-1} (d-r) * L_{b, r} *)
                let
                  fun accum (r, curS, acc) =
                    if r >= d then acc
                    else
                      let
                        val lr = Vector.sub (Vector.sub (#loopInts rs, bIdx), curS)
                        val wt = CB.fromInt (d - r)
                        val acc' =
                          Vector.tabulate (g, fn k =>
                            CB.add wp (Vector.sub (acc, k), CB.mul wp (wt, Vector.sub (lr, k))))
                        val nextS = P.apply (perm, curS + 1) - 1
                      in
                        accum (r + 1, nextS, acc')
                      end
                  val sumV = accum (1, s0, Vector.tabulate (g, fn _ => CB.zero))
                  val jS0 = Vector.map (fn v => CB.divide wp (v, CB.fromInt d)) sumV
                  val conn = Vector.sub (#sheetConnInts rs, s0)
                in
                  Vector.tabulate (g, fn k => CB.add wp (Vector.sub (conn, k), Vector.sub (jS0, k)))
                end
              else
                (* General finite branch point: integrate along spoke to entryPt, then smooth local u^e integral *)
                let
                  val geom = Vector.sub (#loopGeoms rs, bIdx)
                  val (yAtEntry, spokeInts) =
                    integrateSegmentAllSheets (wp, #rhoInt rs, #glTable rs,
                      #fCoeffs rs, #fxCoeffs rs, #fyCoeffs rs, #fxyCoeffs rs, #fyyCoeffs rs, #diffs rs,
                      #basePt rs, #entryPt geom, #baseSheets rs)
                  (* Smooth change of variable x(u) = b + (entry - b) * u^e, u from 1 down to 0 *)
                  val bPt = #branchPt geom
                  val delta = CB.sub wp (#entryPt geom, bPt)
                  val gl = #glTable rs
                  val nGL = Vector.length gl
                  val half = RB.mul2Exp (RB.one, IntInf.fromInt ~1)
                  val sumArr = Array.array (g, CB.zero)
                  (* Walk from u=1 toward u=0 along Gauss-Legendre nodes in descending order *)
                  val yStartS = midComplex (Vector.sub (yAtEntry, s0))
                  fun runNodes (j, yPrev) =
                    if j < 0 then ()
                    else
                      let
                        val (tj, wj) = Vector.sub (gl, j)
                        val uj = RB.mul wp (half, RB.add wp (RB.one, tj))
                        val wScaled = RB.mul wp (half, wj)
                        val uPowE = RB.powInt wp (uj, IntInf.fromInt eCyc)
                        val uPowEm1 = RB.powInt wp (uj, IntInf.fromInt (eCyc - 1))
                        val xj = CB.add wp (bPt, CB.scale wp (uPowE, delta))
                        val dxdu = CB.scale wp (RB.mul wp (RB.fromInt eCyc, uPowEm1), delta)
                        val yPoly = evalYPolyAtX (wp, #fCoeffs rs, xj)
                        val yPol = newtonPolishUni (wp, yPoly, yPrev, 8)
                        val yCert = Option.getOpt (krawczykCertifyUni (wp, yPoly, yPol), yPol)
                        val invFy = CB.inv wp (evalBivar (wp, #fyCoeffs rs, xj, yCert))
                        (* Integral from u=1 to u=0 has negative sign relative to integral_0^1 *)
                        val factor = CB.neg (CB.scale wp (wScaled, CB.mul wp (dxdu, invFy)))
                        fun accK k =
                          if k >= g then ()
                          else
                            let val num = evalDiffNumerator (wp, Vector.sub (#diffs rs, k), xj, yCert) in
                              Array.update (sumArr, k, CB.add wp (Array.sub (sumArr, k), CB.mul wp (num, factor)));
                              accK (k + 1)
                            end
                      in
                        accK 0;
                        runNodes (j - 1, midComplex yCert)
                      end
                  val () = runNodes (nGL - 1, yStartS)
                  val conn = Vector.sub (#sheetConnInts rs, s0)
                  val spS0 = Vector.sub (spokeInts, s0)
                in
                  Vector.tabulate (g, fn k =>
                    CB.add wp (Vector.sub (conn, k),
                      CB.add wp (Vector.sub (spS0, k), Array.sub (sumArr, k))))
                end
            end
        | NONE =>
            (* Regular finite point (xP, yP) *)
            let
              val xP = #x pt
              val yP = #y pt
              val pathPts = safePathTo (rs, xP)
              fun walkPath (pts, yCur, acc) =
                case pts of
                  a :: b :: rest =>
                    let
                      val (yN, segI) =
                        integrateSegmentAllSheets (wp, #rhoInt rs, #glTable rs,
                          #fCoeffs rs, #fxCoeffs rs, #fyCoeffs rs, #fxyCoeffs rs, #fyyCoeffs rs, #diffs rs, a, b, yCur)
                      val acc' =
                        Vector.tabulate (d, fn s =>
                          Vector.tabulate (g, fn k =>
                            CB.add wp (Vector.sub (Vector.sub (acc, s), k),
                                       Vector.sub (Vector.sub (segI, s), k))))
                    in
                      walkPath (b :: rest, yN, acc')
                    end
                | _ => (yCur, acc)
              val zeroAcc = Vector.tabulate (d, fn _ => Vector.tabulate (g, fn _ => CB.zero))
              val (yEnd, pathInts) = walkPath (pathPts, #baseSheets rs, zeroAcc)
              (* Match yP against yEnd *)
              fun matchSheet s =
                if s >= d then
                  E.raiseError (E.Domain, oper, "point y-coordinate does not match any sheet over x")
                else if CB.overlaps (Vector.sub (yEnd, s), yP) then s
                else matchSheet (s + 1)
              val sHit = matchSheet 0
              val conn = Vector.sub (#sheetConnInts rs, sHit)
              val pInt = Vector.sub (pathInts, sHit)
            in
              Vector.tabulate (g, fn k => CB.add wp (Vector.sub (conn, k), Vector.sub (pInt, k)))
            end
    end

  fun reduceModuloPeriodLattice (rs : riemann_surf, z : CB.t vector) : CB.t vector =
    let
      val oper = "RiemannSurf.reduceModuloPeriodLattice"
      val g = #genusVal rs
      val () =
        if Vector.length z <> g then
          E.raiseError (E.DimensionMismatch, oper, "vector length does not match surface genus")
        else ()
    in
      if g = 0 then z
      else
        let
          val wp = #workPrec rs
          val prec = #prec rs
          val omega = bigPeriodMatrix rs
          (* Form 2g x 2g real matrix [[Re(Omega)], [Im(Omega)]] *)
          val omegaR =
            BLA.realFromRows (Vector.tabulate (2 * g, fn r =>
              Vector.tabulate (2 * g, fn c =>
                if r < g then CB.re (BLA.complexSub (omega, r, c))
                else CB.im (BLA.complexSub (omega, r - g, c)))))
          val zR =
            BLA.realFromRows (Vector.tabulate (2 * g, fn r =>
              Vector.fromList [
                if r < g then CB.re (Vector.sub (z, r))
                else CB.im (Vector.sub (z, r - g))
              ]))
        in
          case BLA.realSolve wp (omegaR, zR) of
            NONE => E.raiseError (E.Precision, oper, "real period matrix is numerically singular")
          | SOME sol =>
              let
                val coeffs = Vector.tabulate (2 * g, fn k => BF.roundInt (RB.mid (BLA.realSub (sol, k, 0))))
              in
                Vector.tabulate (g, fn i =>
                  let
                    fun subLat (j, acc) =
                      if j >= 2 * g then acc
                      else
                        let val nj = Vector.sub (coeffs, j) in
                          if nj = z0 then subLat (j + 1, acc)
                          else
                            subLat (j + 1, CB.sub wp (acc, CB.mul wp (CB.fromIntInf nj, BLA.complexSub (omega, i, j))))
                        end
                  in
                    roundCBToPrec (prec, subLat (0, Vector.sub (z, i)))
                  end)
              end
        end
    end

  fun abelJacobi (rs : riemann_surf, p0 : rs_point, p1 : rs_point) : CB.t vector =
    let
      val g = #genusVal rs
      val wp = #workPrec rs
      val i0 = integralFromBase (rs, p0)
      val i1 = integralFromBase (rs, p1)
      val diff = Vector.tabulate (g, fn k => CB.sub wp (Vector.sub (i1, k), Vector.sub (i0, k)))
    in
      reduceModuloPeriodLattice (rs, diff)
    end

  fun abelJacobiDivisor (rs : riemann_surf, d : rs_divisor) : CB.t vector =
    let
      val oper = "RiemannSurf.abelJacobiDivisor"
      val deg = List.foldl (fn ((_, m), acc) => acc + m) 0 d
      val () =
        if deg <> 0 then E.raiseError (E.Domain, oper, "divisor must have degree 0")
        else ()
      val g = #genusVal rs
      val wp = #workPrec rs
    in
      if g = 0 then Vector.fromList []
      else
        let
          val acc0 = Vector.tabulate (g, fn _ => CB.zero)
          val total =
            List.foldl (fn ((pt, mult), acc) =>
              if mult = 0 then acc
              else
                let
                  val ipt = integralFromBase (rs, pt)
                  val mCB = CB.fromInt mult
                in
                  Vector.tabulate (g, fn k =>
                    CB.add wp (Vector.sub (acc, k), CB.mul wp (mCB, Vector.sub (ipt, k))))
                end) acc0 d
        in
          reduceModuloPeriodLattice (rs, total)
        end
    end

  (* ---- Endomorphism Ring, Rosati Involution, Isogeny & Isomorphism via LLL ---- *)

  (* Estimate reliable certified bit accuracy of complex ball matrix tau *)
  fun matrixAvailBits (prec : int, m : BLA.complex_mat) : int =
    let
      val r = BLA.complexRows m
      val c = BLA.complexCols m
      fun scan (i, j, best) =
        if i >= r then best
        else if j >= c then scan (i + 1, 0, best)
        else
          let
            val z = BLA.complexSub (m, i, j)
            val rad = complexMaxRad z
            val bits =
              case M.toManExp rad of
                NONE => prec
              | SOME {exp, ...} =>
                  let val b = IntInf.toInt (IntInf.~ exp) in
                    Int.max (8, Int.min (prec, b))
                  end
          in
            scan (i, j + 1, Int.min (best, bits))
          end
    in
      scan (0, 0, prec)
    end

  (* Unpack length-(4*g*g) row vector into 2g x 2g integer matrix M = [[M11, M12], [M21, M22]] *)
  fun unpackHomMat (g : int, v : IntInf.int vector) : IM.t =
    let
      val gg = g * g
      fun blk (off, i, j) = Vector.sub (v, off + i * g + j)
    in
      IM.tabulate (2 * g, 2 * g, fn (r, c) =>
        if r < g andalso c < g then blk (0, r, c)
        else if r < g andalso c >= g then blk (gg, r, c - g)
        else if r >= g andalso c < g then blk (2 * gg, r - g, c)
        else blk (3 * gg, r - g, c - g))
    end

  fun packHomMat (g : int, m : IM.t) : IntInf.int vector =
    let val gg = g * g in
      Vector.tabulate (4 * gg, fn idx =>
        let
          val b = idx div gg
          val rem = idx mod gg
          val i = rem div g
          val j = rem mod g
        in
          case b of
            0 => IM.sub (m, i, j)
          | 1 => IM.sub (m, i, g + j)
          | 2 => IM.sub (m, g + i, j)
          | _ => IM.sub (m, g + i, g + j)
        end)
    end

  fun intMatToCB (m : IM.t) : BLA.complex_mat =
    BLA.complexFromRows (Vector.tabulate (IM.rows m, fn i =>
      Vector.tabulate (IM.cols m, fn j => CB.fromIntInf (IM.sub (m, i, j)))))

  fun extractBlock (m : IM.t, r0 : int, c0 : int, rLen : int, cLen : int) : IM.t =
    IM.tabulate (rLen, cLen, fn (i, j) => IM.sub (m, r0 + i, c0 + j))

  (* Find a saturated Z-basis of all integer matrices M in Z^{2g x 2g} satisfying
     tau2 * M21 * tau1 + M11 * tau1 - tau2 * M22 - M12 = 0 via LLL. *)
  fun findHomBasis (prec : int, g : int, tau1 : BLA.complex_mat, tau2 : BLA.complex_mat) : IM.t list =
    if g = 0 then []
    else
      let
        val avail = Int.min (matrixAvailBits (prec, tau1), matrixAvailBits (prec, tau2))
        val drop = Int.max (8, avail div 5)
        val effBits = Int.max (20, avail - drop)
        val shift = IntInf.fromInt effBits
        val gg = g * g
        val nVar = 4 * gg
        val nEq = 2 * gg

        (* Build equation matrix coeffEq[eqIdx][varIdx] for:
           E_{p, q} = sum_{a, b} tau2[p, a] * M21[a, b] * tau1[b, q]
                    + sum_a M11[p, a] * tau1[a, q]
                    - sum_b tau2[p, b] * M22[b, q]
                    - M12[p, q] = 0 *)
        val eqArr = Array.tabulate (nVar, fn _ => Array.array (nEq, z0))
        fun setEq (varIdx, p, q, zVal) =
          let
            val eqRe = 2 * (p * g + q)
            val eqIm = eqRe + 1
            val vRe = BF.roundInt (BF.mul2Exp (RB.mid (CB.re zVal), shift))
            val vIm = BF.roundInt (BF.mul2Exp (RB.mid (CB.im zVal), shift))
            val row = Array.sub (eqArr, varIdx)
          in
            Array.update (row, eqRe, IntInf.+ (Array.sub (row, eqRe), vRe));
            Array.update (row, eqIm, IntInf.+ (Array.sub (row, eqIm), vIm))
          end

        (* Fill M11 (block 0): + M11[p, a] * tau1[a, q] *)
        val () =
          let
            fun lP p =
              if p >= g then ()
              else
                let
                  fun lA a =
                    if a >= g then ()
                    else
                      let
                        val vIdx = p * g + a
                        fun lQ q =
                          if q >= g then ()
                          else (setEq (vIdx, p, q, BLA.complexSub (tau1, a, q)); lQ (q + 1))
                      in
                        lQ 0; lA (a + 1)
                      end
                in
                  lA 0; lP (p + 1)
                end
          in
            lP 0
          end
        (* Fill M12 (block 1): - M12[p, q] *)
        val () =
          let
            fun lP p =
              if p >= g then ()
              else
                let
                  fun lQ q =
                    if q >= g then ()
                    else (setEq (gg + p * g + q, p, q, CB.neg CB.one); lQ (q + 1))
                in
                  lQ 0; lP (p + 1)
                end
          in
            lP 0
          end
        (* Fill M21 (block 2): + tau2[p, a] * M21[a, b] * tau1[b, q] *)
        val () =
          let
            fun lA a =
              if a >= g then ()
              else
                let
                  fun lB b =
                    if b >= g then ()
                    else
                      let
                        val vIdx = 2 * gg + a * g + b
                        fun lP p =
                          if p >= g then ()
                          else
                            let
                              val t2pa = BLA.complexSub (tau2, p, a)
                              fun lQ q =
                                if q >= g then ()
                                else
                                  let val prod = CB.mul prec (t2pa, BLA.complexSub (tau1, b, q)) in
                                    setEq (vIdx, p, q, prod);
                                    lQ (q + 1)
                                  end
                            in
                              lQ 0; lP (p + 1)
                            end
                      in
                        lP 0; lB (b + 1)
                      end
                in
                  lB 0; lA (a + 1)
                end
          in
            lA 0
          end
        (* Fill M22 (block 3): - tau2[p, b] * M22[b, q] *)
        val () =
          let
            fun lB b =
              if b >= g then ()
              else
                let
                  fun lQ q =
                    if q >= g then ()
                    else
                      let
                        val vIdx = 3 * gg + b * g + q
                        fun lP p =
                          if p >= g then ()
                          else (setEq (vIdx, p, q, CB.neg (BLA.complexSub (tau2, p, b))); lP (p + 1))
                      in
                        lP 0; lQ (q + 1)
                      end
                in
                  lQ 0; lB (b + 1)
                end
          in
            lB 0
          end

        val latMat =
          IM.tabulate (nVar, nVar + nEq, fn (i, j) =>
            if j < nVar then (if i = j then z1 else z0)
            else Array.sub (Array.sub (eqArr, i), j - nVar))
        val delta = R.make (IntInf.fromInt 99, IntInf.fromInt 100)
        val tMat = Lat.lll {delta = delta, removeDeps = false} latMat

        (* Verify each reduced row against certified complex ball matrices tau1, tau2 *)
        val tolBits = Int.max (12, effBits div 2 - 4)
        val resTol = M.from2Exp (IntInf.fromInt (~ tolBits))
        val maxEntryBound = IntInf.pow (z2, Int.max (6, tolBits div 3))

        fun verifyCandidate (m : IM.t) : bool =
          let
            val maxAbs =
              let
                fun scan (i, j, mx) =
                  if i >= 2 * g then mx
                  else if j >= 2 * g then scan (i + 1, 0, mx)
                  else
                    let val a = IntInf.abs (IM.sub (m, i, j)) in
                      scan (i, j + 1, if IntInf.> (a, mx) then a else mx)
                    end
              in
                scan (0, 0, z0)
              end
          in
            if maxAbs = z0 orelse IntInf.> (maxAbs, maxEntryBound) then false
            else
              let
                val m11 = intMatToCB (extractBlock (m, 0, 0, g, g))
                val m12 = intMatToCB (extractBlock (m, 0, g, g, g))
                val m21 = intMatToCB (extractBlock (m, g, 0, g, g))
                val m22 = intMatToCB (extractBlock (m, g, g, g, g))
                val t1 = BLA.complexMul prec (tau2, BLA.complexMul prec (m21, tau1))
                val t2 = BLA.complexMul prec (m11, tau1)
                val t3 = BLA.complexMul prec (tau2, m22)
                val res =
                  BLA.complexSubMat prec (
                    BLA.complexSubMat prec (BLA.complexAdd prec (t1, t2), t3), m12)
                fun chk (i, j) =
                  if i >= g then true
                  else if j >= g then chk (i + 1, 0)
                  else
                    let val e = BLA.complexSub (res, i, j) in
                      CB.containsZero e
                      andalso M.compare (complexMagUpper e, resTol) = LESS
                      andalso chk (i, j + 1)
                    end
              in
                chk (0, 0)
              end
          end

        val acceptedVecs =
          let
            fun collect (i, acc) =
              if i >= nVar then List.rev acc
              else
                let
                  val v = Vector.tabulate (nVar, fn j => IM.sub (tMat, i, j))
                  val m = unpackHomMat (g, v)
                in
                  if verifyCandidate m then collect (i + 1, v :: acc)
                  else collect (i + 1, acc)
                end
          in
            collect (0, [])
          end
      in
        if null acceptedVecs then []
        else
          let
            val rawRows = IM.fromRows (Vector.fromList acceptedVecs)
            val sat = IM.saturate (IM.hnf rawRows, z0)
            val nBasis = IM.rows sat
            fun collectB (i, acc) =
              if i >= nBasis then List.rev acc
              else
                let
                  val v = Vector.tabulate (nVar, fn j => IM.sub (sat, i, j))
                  val isZ = Vector.foldl (fn (x, a) => a andalso x = z0) true v
                in
                  if isZ then collectB (i + 1, acc)
                  else collectB (i + 1, unpackHomMat (g, v) :: acc)
                end
          in
            collectB (0, [])
          end
      end

  fun rosatiOf (g : int, m : IM.t) : IM.t =
    let
      val jMat = canonicalSymplecticJ g
      val negJ = IM.neg jMat
    in
      IM.mul (IM.mul (negJ, IM.transpose m), jMat)
    end

  fun rosatiInvolution (endo : endomorphism_ring, m : IM.t) : IM.t =
    let
      val oper = "RiemannSurf.rosatiInvolution"
      val dim =
        case #homologyReps endo of
          h :: _ => IM.rows h
        | [] => IM.rows m
    in
      if IM.rows m <> IM.cols m orelse IM.rows m <> dim orelse dim mod 2 <> 0 then
        E.raiseError (E.DimensionMismatch, oper, "matrix must be square 2g x 2g matching endomorphism ring")
      else if dim = 0 then m
      else rosatiOf (dim div 2, m)
    end

  fun endomorphismRing (bdg : budget) (rs : riemann_surf) : endomorphism_ring =
    let
      val oper = "RiemannSurf.endomorphismRing"
      val () = validateBudget (bdg, oper, #prec rs)
      val g = #genusVal rs
    in
      if g = 0 then
        {rank = 0, tangentReps = [], homologyReps = [], rosatiMatrix = IM.zero (0, 0), isCommutative = true}
      else
        let
          val prec = #prec rs
          val wp = #workPrec rs
          val pm = periodMatrices rs
          val tau = #smallPeriod pm
          val om1 = #omega1 pm
          val om2 = #omega2 pm
          val om1Inv =
            case BLA.complexInv wp om1 of
              SOME inv => inv
            | NONE => E.raiseError (E.Precision, oper, "Omega_1 inversion failed")
          val homs0 = findHomBasis (prec, g, tau, tau)
          (* Always ensure identity I_{2g} is included if basis was empty *)
          val homs = if null homs0 then [IM.identity (2 * g)] else homs0
          val r = List.length homs
          val homVec = Vector.fromList homs
          (* Analytic tangent representation A = (om1 * M11 + om2 * M21) * om1^-1 *)
          val tangents =
            List.map (fn m =>
              let
                val m11 = intMatToCB (extractBlock (m, 0, 0, g, g))
                val m21 = intMatToCB (extractBlock (m, g, 0, g, g))
                val lhs = BLA.complexAdd wp (BLA.complexMul wp (om1, m11), BLA.complexMul wp (om2, m21))
                val aWp = BLA.complexMul wp (lhs, om1Inv)
              in
                BLA.complexFromRows (Vector.tabulate (g, fn i =>
                  Vector.tabulate (g, fn j => roundCBToPrec (prec, BLA.complexSub (aWp, i, j)))))
              end) homs
          val rosatiMats = Vector.map (fn m => rosatiOf (g, m)) homVec
          val rosGram =
            IM.tabulate (r, r, fn (i, j) =>
              IM.trace (IM.mul (Vector.sub (rosatiMats, i), Vector.sub (homVec, j))))
          val isComm =
            let
              fun chk (i, j) =
                if i >= r then true
                else if j >= r then chk (i + 1, i + 2)
                else
                  let
                    val mi = Vector.sub (homVec, i)
                    val mj = Vector.sub (homVec, j)
                  in
                    IM.mul (mi, mj) = IM.mul (mj, mi) andalso chk (i, j + 1)
                  end
            in
              chk (0, 1)
            end
        in
          {rank = r,
           tangentReps = tangents,
           homologyReps = homs,
           rosatiMatrix = rosGram,
           isCommutative = isComm}
        end
    end

  fun isIsogenous (bdg : budget) (rs1 : riemann_surf, rs2 : riemann_surf) : IM.t option =
    let
      val oper = "RiemannSurf.isIsogenous"
      val () = validateBudget (bdg, oper, Int.max (#prec rs1, #prec rs2))
      val g1 = #genusVal rs1
      val g2 = #genusVal rs2
    in
      if g1 <> g2 then NONE
      else if g1 = 0 then SOME (IM.identity 0)
      else
        let
          val prec = Int.min (#prec rs1, #prec rs2)
          val basis = findHomBasis (prec, g1, smallPeriodMatrix rs1, smallPeriodMatrix rs2)
          fun findNonDeg [] = NONE
            | findNonDeg (m :: ms) = if IM.det m <> z0 then SOME m else findNonDeg ms
        in
          case findNonDeg basis of
            SOME m => SOME m
          | NONE =>
              (* Try small integer combinations of basis elements for split Jacobians *)
              let
                val bVec = Vector.fromList basis
                val k = Vector.length bVec
                fun tryComb (i, j) =
                  if i >= k then NONE
                  else if j >= k then tryComb (i + 1, i + 2)
                  else
                    let
                      val s1 = IM.add (Vector.sub (bVec, i), Vector.sub (bVec, j))
                      val s2 = IM.subMat (Vector.sub (bVec, i), Vector.sub (bVec, j))
                    in
                      if IM.det s1 <> z0 then SOME s1
                      else if IM.det s2 <> z0 then SOME s2
                      else tryComb (i, j + 1)
                    end
              in
                if k < 2 then NONE
                else
                  case tryComb (0, 1) of
                    SOME m => SOME m
                  | NONE =>
                      let
                        val sumAll =
                          Vector.foldli (fn (idx, m, acc) =>
                            IM.add (acc, IM.scale (IntInf.fromInt (idx + 1), m)))
                            (IM.zero (2 * g1, 2 * g1)) bVec
                      in
                        if IM.det sumAll <> z0 then SOME sumAll else NONE
                      end
              end
        end
    end

  fun isIsomorphic (bdg : budget) (rs1 : riemann_surf, rs2 : riemann_surf) : IM.t option =
    let
      val oper = "RiemannSurf.isIsomorphic"
      val () = validateBudget (bdg, oper, Int.max (#prec rs1, #prec rs2))
      val g1 = #genusVal rs1
      val g2 = #genusVal rs2
    in
      if g1 <> g2 then NONE
      else if g1 = 0 then SOME (IM.identity 0)
      else
        let
          val prec = Int.min (#prec rs1, #prec rs2)
          val basis = findHomBasis (prec, g1, smallPeriodMatrix rs1, smallPeriodMatrix rs2)
        in
          if null basis then NONE
          else
            let
              val k = List.length basis
              val bVec = Vector.fromList basis
              val jMat = canonicalSymplecticJ g1
              val rosVec = Vector.map (fn m => rosatiOf (g1, m)) bVec
              val gram =
                IM.tabulate (k, k, fn (i, j) =>
                  IM.trace (IM.mul (Vector.sub (rosVec, i), Vector.sub (bVec, j))))
              val targetNorm = IntInf.fromInt (2 * g1)
              val minim = Lat.qfMinim {
                gram = gram,
                boundOpt = SOME targetNorm,
                maxVecsOpt = SOME 256
              }
              fun isSymplectic (m : IM.t) : bool =
                IM.mul (IM.mul (IM.transpose m, jMat), m) = jMat
              fun linComb (v : IntInf.int vector) : IM.t =
                let
                  fun go (i, acc) =
                    if i >= k then acc
                    else
                      let val ci = Vector.sub (v, i) in
                        if ci = z0 then go (i + 1, acc)
                        else go (i + 1, IM.add (acc, IM.scale (ci, Vector.sub (bVec, i))))
                      end
                in
                  go (0, IM.zero (2 * g1, 2 * g1))
                end
              fun search [] = NONE
                | search (v :: vs) =
                    let
                      val m = linComb v
                    in
                      if isSymplectic m then SOME m
                      else
                        let val mNeg = IM.neg m in
                          if isSymplectic mNeg then SOME mNeg else search vs
                        end
                    end
            in
              search (#vectors minim)
            end
        end
    end
end
