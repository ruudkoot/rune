(* Dembele-Donnelly-Voight Hilbert modular forms over totally real number fields
   via definite quaternion Eichler orders: left ideal classes, Eichler mass,
   parallel and higher even-weight spaces, Hecke operators T_p, Atkin-Lehner
   involutions W_p, cuspidal subspaces, and Hecke newform decomposition.

   Implements: HILBERT_MF *)

structure HilbertMF :> HILBERT_MF =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val r0 = Rational.zero
  val r1 = Rational.one
  val r2 = Rational.fromInt 2

  type newform = {
    dimension : int,
    basis : RatMat.t,
    eigenvalue : Ideal.t -> Rational.t option,
    minPoly : Ideal.t -> RatPoly.t
  }

  (* Higher-weight block metadata for each orbit class *)
  type weight_block = {
    offset : int,
    dimBlock : int,
    colBasis : RatMat.t (* repDim x dimBlock *)
  }

  datatype weight_mode =
      ParallelTwo
    | HigherQuadParallel of {
        halfD : int,               (* d = k - 2 = 2 * halfD >= 2 *)
        repDim : int,              (* (d + 1)^2 *)
        tauAuto : RatPoly.t,       (* nontrivial Galois automorphism of real quadratic F *)
        blocks : weight_block vector
      }
    | HigherQuadMixed of {
        halfD1 : int,
        halfD2 : int,
        repDim : int,              (* 2 * (d1 + 1) * (d2 + 1) *)
        tauAuto : RatPoly.t,
        blocks : weight_block vector
      }
    | HigherRat of {
        halfD : int,               (* d = k - 2 = 2 * halfD >= 2 *)
        repDim : int,              (* d + 1 *)
        blocks : weight_block vector
      }

  type t = {
    fld : Nf.t,
    bnf : Bnf.t,
    lev : Ideal.t,
    eichlerLev : Ideal.t,
    wt : int list,
    alg : QuatAlg.quat_nf,
    omax : QuatAlg.order_nf,
    ord : QuatAlg.order_nf,
    localEichlerOrders : (Nf.prime_ideal * int * QuatAlg.order_nf) list,
    allClassCount : int,
    allUnitIndices : int vector,
    orbitReps : QuatAlg.ideal_nf vector,
    orbitWeights : Rational.t vector, (* 1 / w_i (scaled by orbit multiplicity when h_F > 1) *)
    massVal : Rational.t,
    mode : weight_mode,
    totalDim : int,
    eisenBasis : RatMat.t,
    cuspBasis : RatMat.t,
    budget : MathBudget.t
  }

  (* ---- Small integer and number-field helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then i1
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in go (IntInf.* (base, base), k div 2, acc') end
      in
        go (b, e, i1)
      end

  fun nfFromInt (k : Nf.t, c : IntInf.int) : Nf.elt =
    let val d = Nf.degree k in
      Nf.fromCoords (Vector.tabulate (d, fn i => if i = 0 then Rational.fromIntInf c else r0))
    end

  fun nfFromRat (k : Nf.t, c : Rational.t) : Nf.elt =
    let val d = Nf.degree k in
      Nf.fromCoords (Vector.tabulate (d, fn i => if i = 0 then c else r0))
    end

  fun primeNorm (pr : Nf.prime_ideal) : IntInf.int = powInf (#p pr, #f pr)

  fun samePrime (k : Nf.t, p1 : Nf.prime_ideal, p2 : Nf.prime_ideal) : bool =
    #p p1 = #p p2 andalso #f p1 = #f p2 andalso
    Ideal.fromPrime (k, p1) = Ideal.fromPrime (k, p2)

  fun scaleIdealByNfIdl (idl : QuatAlg.ideal_nf, cIdl : Ideal.t) : QuatAlg.ideal_nf =
    let
      val alg = QuatAlg.idealAlgNf idl
      val k = QuatAlg.centerNf alg
      val pm = QuatAlg.idealPseudoMatNf idl
      val idls' = Vector.map (fn a => Ideal.mul (k, cIdl, a)) (#ideals pm)
    in
      QuatAlg.idealFromPseudoMatNf (alg, {rows = #rows pm, ideals = idls'})
    end

  (* ---- Exact Serre w_2(F) and Dedekind zeta_F(-1) for degree >= 3 ---- *)

  fun serreW2 (degF : int) : IntInf.int =
    let
      val twoD = 2 * degF
      (* p^n | w_2(F) requires (p - 1) * p^(n - 1) | 2*d for odd p, and 2^(n - 2) | 2*d for p = 2 *)
      fun v2 k = if k mod 2 = 0 then 1 + v2 (k div 2) else 0
      val pow2 = powInf (i2, v2 twoD + 2)
      fun oddPrimes (p : int, acc : IntInf.int) : IntInf.int =
        if p - 1 > twoD then acc
        else if not (Prime.isPrime (IntInf.fromInt p)) then oddPrimes (p + 2, acc)
        else if twoD mod (p - 1) <> 0 then oddPrimes (p + 2, acc)
        else
          let
            fun vp (x, c) = if x mod p = 0 then vp (x div p, c + 1) else c
            val e = 1 + vp (twoD div (p - 1), 0)
          in
            oddPrimes (p + 2, IntInf.* (acc, powInf (IntInf.fromInt p, e)))
          end
    in
      oddPrimes (3, pow2)
    end

  fun dedekindZetaMinusOneExact (k : Nf.t) : Rational.t =
    let
      val d = Nf.degree k
      val dF = Nf.fieldDisc k
    in
      if d = 1 then Rational.make (IntInf.fromInt ~1, IntInf.fromInt 12)
      else if d = 2 then
        let
          val b0 = if IntInf.rem (dF, i2) = i0 then i0 else i1
          fun loop (b, acc) =
            let val b2 = IntInf.* (b, b) in
              if IntInf.>= (b2, dF) then acc
              else
                let
                  val m = IntInf.quot (IntInf.- (dF, b2), i4)
                  val s = ArithFn.sigma (m, 1)
                  val term = if b = i0 then s else IntInf.* (i2, s)
                in
                  loop (IntInf.+ (b, i2), IntInf.+ (acc, term))
                end
            end
        in
          Rational.make (loop (b0, i0), IntInf.fromInt 60)
        end
      else
        (* Certified analytic evaluation via LSeries functional equation + Serre w_2(F) *)
        let
          val prec = 128
          val w2 = serreW2 d
          val spec : LSeries.spec = {
            an = fn _ => fn n =>
              let val cs = Bnf.dirZetaK (k, n) in
                Vector.map (fn c => ComplexBall.fromRealBall (RealBall.fromIntInf c)) cs
              end,
            dualAn = NONE,
            gammaShifts = List.tabulate (d, fn _ => ComplexBall.zero),
            weight = 1,
            conductor = RealBall.fromIntInf dF,
            rootNumber = SOME ComplexBall.one,
            poles = []
          }
          val box : LSeries.domain_box = {
            center = RealBall.fromInt 2,
            halfWidth = RealBall.fromInt 0,
            tMax = RealBall.fromInt 0,
            derivOrder = 0
          }
          val ldata = LSeries.init prec (spec, box)
          val z2Approx = LSeries.eval prec (ldata, ComplexBall.fromInt 2, 0)
          val z2Re = ComplexBall.re (#value z2Approx)
          val piBall = RealConst.pi prec
          val twoPiSq = RealBall.mul prec (RealBall.fromInt 2, RealBall.mul prec (piBall, piBall))
          val denom = RealBall.powInt prec (twoPiSq, IntInf.fromInt d)
          val dfBall = RealBall.fromIntInf dF
          val df32 = RealBall.mul prec (dfBall, RealBall.sqrt prec dfBall)
          val absVal = RealBall.divide prec (RealBall.mul prec (df32, z2Re), denom)
          val scaled = RealBall.mul prec (RealBall.fromIntInf w2, absVal)
          val sign = if d mod 2 = 1 then IntInf.fromInt ~1 else i1
          val numOpt = RealBall.roundInt scaled
        in
          case numOpt of
            SOME num =>
              if RealBall.containsInt (scaled, num) then Rational.make (IntInf.* (sign, num), w2)
              else MathError.raiseError (MathError.Precision, "HilbertMF.hilbertSpace",
                     "unable to certify exact rational zeta_F(-1) at working precision")
          | NONE =>
              MathError.raiseError (MathError.Precision, "HilbertMF.hilbertSpace",
                "unable to certify exact rational zeta_F(-1) at working precision")
        end
    end

  fun computeEichlerMass (bnf : Bnf.t, ord : QuatAlg.order_nf, ramPrimes : Nf.prime_ideal list) : Rational.t =
    let
      val k = Bnf.nf bnf
      val d = Nf.degree k
    in
      if d <= 2 then QuatAlg.eichlerMassNf (bnf, ord)
      else
        let
          val zetaM1 = Rational.abs (dedekindZetaMinusOneExact k)
          val hK = AbelianGroup.order (#group (Bnf.classGroup bnf))
          val lev = QuatAlg.orderLevelNf ord
          val nFacs = if lev = Ideal.fromInt (k, i1) then [] else Ideal.factor (k, lev)
          val phiD = List.foldl (fn (pr, acc) =>
            IntInf.* (acc, IntInf.- (primeNorm pr, i1))) i1 ramPrimes
          val psiN = List.foldl (fn ((pr, e), acc) =>
            let val qPr = primeNorm pr in
              IntInf.* (acc, IntInf.* (powInf (qPr, e - 1), IntInf.+ (qPr, i1)))
            end) i1 nFacs
          val twoScale = Rational.make (i1, powInf (i2, d - 1))
        in
          Rational.* (Rational.* (twoScale, zetaM1),
            Rational.fromIntInf (IntInf.* (hK, IntInf.* (phiD, psiN))))
        end
    end

  (* ---- Budgeted left ideal class enumeration certified by Eichler mass ---- *)

  fun enumerateLeftIdealClasses (bnf : Bnf.t, ord : QuatAlg.order_nf,
                                 targetMass : Rational.t, budget : MathBudget.t)
        : (QuatAlg.ideal_nf * int) list =
    let
      val alg = QuatAlg.orderAlgNf ord
      val k = QuatAlg.centerNf alg
      val dOrd = QuatAlg.orderDiscriminantNf ord
      val i0Idl = QuatAlg.idealFromOrderNf ord
      val w0 = QuatAlg.unitIndexNf (bnf, ord)
      val m0 = Rational.make (i1, IntInf.fromInt w0)
      val maxSteps = #maxIters budget
      val maxClasses = #maxMatrixDim budget
      fun nextGoodPrimes (p : IntInf.int) : Nf.prime_ideal list * IntInf.int =
        let
          val p' = Prime.nextPrime p
          val prs = List.filter (fn pr => Ideal.valAt (k, dOrd, pr) = 0) (Ideal.primeDec (k, p', NONE))
        in
          if List.null prs then nextGoodPrimes (IntInf.+ (p', i1))
          else (prs, IntInf.+ (p', i1))
        end
      fun isFound (cand : QuatAlg.ideal_nf, found : (QuatAlg.ideal_nf * int) list) : bool =
        List.exists (fn (x, _) => Option.isSome (QuatAlg.isIsomorphicIdealNf (bnf, x, cand))) found
      fun bfs (curPrs : Nf.prime_ideal list, nextRatP : IntInf.int,
               queue : QuatAlg.ideal_nf list, found : (QuatAlg.ideal_nf * int) list,
               curMass : Rational.t, steps : int) : (QuatAlg.ideal_nf * int) list =
        if curMass = targetMass then List.rev found
        else if Rational.> (curMass, targetMass) then
          MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
            "accumulated ideal-class mass exceeded Eichler mass")
        else if steps >= maxSteps orelse List.length found > maxClasses then
          MathError.raiseError (MathError.Budget, "HilbertMF.hilbertSpace",
            "left ideal class enumeration exceeded budget")
        else
          case curPrs of
            [] =>
              let val (prs', np') = nextGoodPrimes nextRatP in
                bfs (prs', np', List.rev (List.map #1 found), found, curMass, steps)
              end
          | pr :: restPrs =>
              (case queue of
                 [] => bfs (restPrs, nextRatP, List.rev (List.map #1 found), found, curMass, steps)
               | curI :: restQ =>
                   let
                     val nbrs = QuatAlg.pNeighborsNf (curI, pr)
                     fun stepNbrs ([], qAcc, fAcc, mAcc, stAcc) = (qAcc, fAcc, mAcc, stAcc)
                       | stepNbrs (nb :: nbs, qAcc, fAcc, mAcc, stAcc) =
                           if mAcc = targetMass then (qAcc, fAcc, mAcc, stAcc)
                           else if stAcc >= maxSteps orelse List.length fAcc > maxClasses then
                             MathError.raiseError (MathError.Budget, "HilbertMF.hilbertSpace",
                               "left ideal class enumeration exceeded budget")
                           else if isFound (nb, fAcc) then
                             stepNbrs (nbs, qAcc, fAcc, mAcc, stAcc + 1)
                           else
                             let
                               val rOrd = QuatAlg.rightOrderNf nb
                               val w = QuatAlg.unitIndexNf (bnf, rOrd)
                               val dm = Rational.make (i1, IntInf.fromInt w)
                             in
                               stepNbrs (nbs, qAcc @ [nb], (nb, w) :: fAcc, Rational.+ (mAcc, dm), stAcc + 1)
                             end
                     val (q', f', m', st') = stepNbrs (nbrs, restQ, found, curMass, steps)
                   in
                     bfs (curPrs, nextRatP, q', f', m', st')
                   end)
    in
      if m0 = targetMass then [(i0Idl, w0)]
      else
        let val (prs0, np0) = nextGoodPrimes i2 in
          bfs (prs0, np0, [i0Idl], [(i0Idl, w0)], m0, 0)
        end
    end

  (* ---- Central Cl(F) orbits and narrow-class Eisenstein fibers ---- *)

  fun isTotallyPositivePrincipal (bnf : Bnf.t, idl : Ideal.t) : bool =
    case #generator (Bnf.isPrincipal (bnf, idl)) of
      NONE => false
    | SOME g =>
        let
          val k = Bnf.nf bnf
          val r1 = Nf.degree k
          val m1 = nfFromInt (k, IntInf.fromInt ~1)
          val uGens = Vector.fromList (m1 :: Bnf.fundUnits bnf)
          val m = Vector.length uGens
          val f2 = #field RingCtx.gf2FiniteFieldCtx
          val signMat = Vector.tabulate (m, fn j =>
            let val sg = Nf.eltSign (k, Vector.sub (uGens, j)) in
              Vector.tabulate (r1, fn i => Vector.sub (sg, i) < 0)
            end)
          val sg = Nf.eltSign (k, g)
          val target = Vector.tabulate (r1, fn i => Vector.sub (sg, i) < 0)
        in
          Option.isSome (MatCtx.inverseImage f2 (signMat, Vector.fromList [target]))
        end

  (* Group all left ideal classes into Cl(F)-orbits under [I] |-> [a * I] *)
  fun groupCentralOrbits (bnf : Bnf.t, allClasses : (QuatAlg.ideal_nf * int) list)
        : (QuatAlg.ideal_nf * Rational.t) list =
    let
      val cl = Bnf.classGroup bnf
      val hF = AbelianGroup.order (#group cl)
    in
      if hF = i1 then
        List.map (fn (idl, w) => (idl, Rational.make (i1, IntInf.fromInt w))) allClasses
      else
        let
          val k = Bnf.nf bnf
          val clGens = #gens cl
          val arr = Vector.fromList allClasses
          val n = Vector.length arr
          fun findIdx (cand : QuatAlg.ideal_nf) : int =
            let
              fun go i =
                if i >= n then
                  MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
                    "scaled ideal class not found in enumerated class list")
                else if Option.isSome (QuatAlg.isIsomorphicIdealNf (bnf, #1 (Vector.sub (arr, i)), cand)) then i
                else go (i + 1)
            in
              go 0
            end
          fun collectOrbit (start : int) : int list =
            let
              fun bfs ([], seen) = seen
                | bfs (idx :: rest, seen) =
                    let
                      val curIdl = #1 (Vector.sub (arr, idx))
                      val nextIdxs = List.map (fn g => findIdx (scaleIdealByNfIdl (curIdl, g))) clGens
                      val (q', seen') = List.foldl (fn (j, (qAcc, sAcc)) =>
                        if List.exists (fn x => x = j) sAcc then (qAcc, sAcc)
                        else (qAcc @ [j], j :: sAcc)) (rest, seen) nextIdxs
                    in
                      bfs (q', seen')
                    end
            in
              bfs ([start], [start])
            end
          fun build (i, visited, acc) =
            if i >= n then List.rev acc
            else if List.exists (fn x => x = i) visited then build (i + 1, visited, acc)
            else
              let
                val orb = collectOrbit i
                val wt = List.foldl (fn (j, s) =>
                  Rational.+ (s, Rational.make (i1, IntInf.fromInt (#2 (Vector.sub (arr, j)))))) r0 orb
                val repIdl = #1 (Vector.sub (arr, i))
                val _ = k
              in
                build (i + 1, orb @ visited, (repIdl, wt) :: acc)
              end
        in
          build (0, [], [])
        end
    end

  (* Match ideal cand against orbitReps up to Cl(F)-scaling, returning (orbitIdx, alpha) *)
  fun matchOrbit (bnf : Bnf.t, orbitReps : QuatAlg.ideal_nf vector, cand : QuatAlg.ideal_nf)
        : int * QuatAlg.elt_nf =
    let
      val k = Bnf.nf bnf
      val cl = Bnf.classGroup bnf
      val hF = AbelianGroup.order (#group cl)
      val m = Vector.length orbitReps
      fun tryDirect i =
        if i >= m then NONE
        else
          case QuatAlg.isIsomorphicIdealNf (bnf, Vector.sub (orbitReps, i), cand) of
            SOME alpha => SOME (i, alpha)
          | NONE => tryDirect (i + 1)
    in
      case tryDirect 0 of
        SOME res => res
      | NONE =>
          if hF = i1 then
            MathError.raiseError (MathError.Domain, "HilbertMF.matchOrbit",
              "ideal failed to match any left ideal class representative")
          else
            (* Generate representatives of Cl(F) and try cand * a *)
            let
              val clGens = #gens cl
              val inverts = AbelianGroup.invariants (#group cl)
              fun enumCl ([], []) = [Ideal.fromInt (k, i1)]
                | enumCl (g :: gs, ord :: ords) =
                    let
                      val tails = enumCl (gs, ords)
                      val oInt = IntInf.toInt ord
                      fun pows (e, cur, acc) =
                        if e >= oInt then acc
                        else pows (e + 1, Ideal.mul (k, cur, g),
                                   acc @ List.map (fn t => Ideal.mul (k, cur, t)) tails)
                    in
                      pows (0, Ideal.fromInt (k, i1), [])
                    end
                | enumCl _ = [Ideal.fromInt (k, i1)]
              val clReps = enumCl (clGens, inverts)
              fun tryScaled [] =
                    MathError.raiseError (MathError.Domain, "HilbertMF.matchOrbit",
                      "ideal failed to match any Cl(F)-orbit representative")
                | tryScaled (a :: rest) =
                    let
                      val candA = scaleIdealByNfIdl (cand, a)
                      fun loop i =
                        if i >= m then NONE
                        else
                          case QuatAlg.isIsomorphicIdealNf (bnf, Vector.sub (orbitReps, i), candA) of
                            SOME alpha => SOME (i, alpha)
                          | NONE => loop (i + 1)
                    in
                      case loop 0 of
                        SOME res => res
                      | NONE => tryScaled rest
                    end
            in
              tryScaled clReps
            end
    end

  (* ---- Higher even-weight algebraic representation Sym^{2r} over F ---- *)

  type quad_nf_elt = Nf.elt * Nf.elt (* c0 + c1 * sqrt(a) over F *)

  fun qnfAdd (k : Nf.t) ((x0, x1) : quad_nf_elt, (y0, y1) : quad_nf_elt) : quad_nf_elt =
    (Nf.eltAdd (k, x0, y0), Nf.eltAdd (k, x1, y1))

  fun qnfMul (k : Nf.t, a : Nf.elt) ((x0, x1) : quad_nf_elt, (y0, y1) : quad_nf_elt) : quad_nf_elt =
    (Nf.eltAdd (k, Nf.eltMul (k, x0, y0), Nf.eltMul (k, a, Nf.eltMul (k, x1, y1))),
     Nf.eltAdd (k, Nf.eltMul (k, x0, y1), Nf.eltMul (k, x1, y0)))

  (* Sym^d representation of x in B = (a, b)_F descended to F^{d+1} for even d = 2r >= 0,
     normalized by nrd(x)^{-r} so F^* acts trivially! *)
  fun symRepOverF (alg : QuatAlg.quat_nf, d : int, x : QuatAlg.elt_nf) : Nf.elt vector vector =
    let
      val k = QuatAlg.centerNf alg
      val zK = Nf.zero k
      val oK = Nf.one k
    in
      if d = 0 then Vector.fromList [Vector.fromList [oK]]
      else
        let
          val (a, b) = QuatAlg.paramsNf alg
          val (x0, x1, x2, x3) = QuatAlg.toCoordsNf x
          val dimV = d + 1
          val r = d div 2
          val qZero : quad_nf_elt = (zK, zK)
          val qOne : quad_nf_elt = (oK, zK)
          val m00 : quad_nf_elt = (x0, x1)
          val m01 : quad_nf_elt = (x2, x3)
          val m10 : quad_nf_elt = (Nf.eltMul (k, b, x2), Nf.eltSub (k, zK, Nf.eltMul (k, b, x3)))
          val m11 : quad_nf_elt = (x0, Nf.eltSub (k, zK, x1))
          val addQ = qnfAdd k
          val mulQ = qnfMul (k, a)
          fun mulLin (p : quad_nf_elt vector, alpha : quad_nf_elt, beta : quad_nf_elt) : quad_nf_elt vector =
            let val n = Vector.length p in
              Vector.tabulate (n + 1, fn i =>
                let
                  val t1 = if i < n then mulQ (beta, Vector.sub (p, i)) else qZero
                  val t2 = if i > 0 then mulQ (alpha, Vector.sub (p, i - 1)) else qZero
                in
                  addQ (t1, t2)
                end)
            end
          fun powLin (alpha, beta, maxDeg) : quad_nf_elt vector vector =
            let
              fun build (deg, prev, acc) =
                if deg > maxDeg then Vector.fromList (List.rev acc)
                else
                  let val cur = mulLin (prev, beta, alpha) in
                    build (deg + 1, cur, cur :: acc)
                  end
              val p0 = Vector.fromList [qOne]
            in
              build (1, p0, [p0])
            end
          val powX = powLin (m00, m10, d)
          val powY = powLin (m01, m11, d)
          fun polyMul (p1 : quad_nf_elt vector, p2 : quad_nf_elt vector) : quad_nf_elt vector =
            let
              val n1 = Vector.length p1
              val n2 = Vector.length p2
            in
              Vector.tabulate (n1 + n2 - 1, fn idx =>
                let
                  val lo = Int.max (0, idx - (n2 - 1))
                  val hi = Int.min (n1 - 1, idx)
                  fun loop (i, acc) =
                    if i > hi then acc
                    else loop (i + 1, addQ (acc, mulQ (Vector.sub (p1, i), Vector.sub (p2, idx - i))))
                in
                  loop (lo, qZero)
                end)
            end
          val colsK = Vector.tabulate (dimV, fn t => polyMul (Vector.sub (powX, d - t), Vector.sub (powY, t)))
          val bPows = Vector.tabulate (r + 1, fn e =>
            if e = 0 then oK else Nf.eltPow (k, b, IntInf.fromInt e))
          val bInvPows = Vector.tabulate (r + 1, fn e => Nf.eltDiv (k, oK, Vector.sub (bPows, e)))
          val twoK = nfFromInt (k, i2)
          val invTwo = Nf.eltDiv (k, oK, twoK)
          val invTwoA = Nf.eltDiv (k, oK, Nf.eltMul (k, twoK, a))
          fun imgBasisCol (j : int) : quad_nf_elt vector =
            if j < r then
              let
                val c1 = Vector.sub (colsK, j)
                val c2 = Vector.sub (colsK, d - j)
                val brj = Vector.sub (bPows, r - j)
              in
                Vector.tabulate (dimV, fn i =>
                  let val (u0, u1) = Vector.sub (c1, i)
                      val (v0, v1) = Vector.sub (c2, i)
                  in
                    (Nf.eltAdd (k, u0, Nf.eltMul (k, brj, v0)),
                     Nf.eltAdd (k, u1, Nf.eltMul (k, brj, v1)))
                  end)
              end
            else if j = r then Vector.sub (colsK, r)
            else
              let
                val t = j - r - 1
                val c1 = Vector.sub (colsK, t)
                val c2 = Vector.sub (colsK, d - t)
                val brt = Vector.sub (bPows, r - t)
              in
                Vector.tabulate (dimV, fn i =>
                  let
                    val (u0, u1) = Vector.sub (c1, i)
                    val (v0, v1) = Vector.sub (c2, i)
                    val d0 = Nf.eltSub (k, u0, Nf.eltMul (k, brt, v0))
                    val d1 = Nf.eltSub (k, u1, Nf.eltMul (k, brt, v1))
                  in
                    (Nf.eltMul (k, a, d1), d0)
                  end)
              end
          val imgCols = Vector.tabulate (dimV, imgBasisCol)
          val nrdPowInv = Nf.eltDiv (k, oK, Nf.eltPow (k, QuatAlg.normNf (alg, x), IntInf.fromInt r))
          fun entry (i, j) : Nf.elt =
            let
              val w = Vector.sub (imgCols, j)
              val raw =
                if i < r then
                  let
                    val (u0, _) = Vector.sub (w, i)
                    val (v0, _) = Vector.sub (w, d - i)
                    val bInv = Vector.sub (bInvPows, r - i)
                  in
                    Nf.eltMul (k, invTwo, Nf.eltAdd (k, u0, Nf.eltMul (k, bInv, v0)))
                  end
                else if i = r then #1 (Vector.sub (w, r))
                else
                  let
                    val t = i - r - 1
                    val (_, u1) = Vector.sub (w, t)
                    val (_, v1) = Vector.sub (w, d - t)
                    val bInv = Vector.sub (bInvPows, r - t)
                  in
                    Nf.eltMul (k, invTwoA, Nf.eltSub (k, u1, Nf.eltMul (k, bInv, v1)))
                  end
            in
              Nf.eltMul (k, nrdPowInv, raw)
            end
        in
          Vector.tabulate (dimV, fn i => Vector.tabulate (dimV, fn j => entry (i, j)))
        end
    end

  (* Build exact Q-matrix of x acting on tau-Hermitian (m x m) matrices over real quadratic F:
     X |-> A * X * (A^tau)^T where A = symRepOverF (alg, d, x).
     Basis of V_Q (dim = m^2):
       - diagonal E_{a,a} (0 <= a < m) with coeff 1 in Q
       - off-diag (a < b): E_{a,b} + E_{b,a} (symmetric Q-part) and w*E_{a,b} + tau(w)*E_{b,a} (w-part) *)
  fun quadParallelRepQ (alg : QuatAlg.quat_nf, d : int, tauAuto : RatPoly.t, x : QuatAlg.elt_nf) : RatMat.t =
    let
      val k = QuatAlg.centerNf alg
      val m = d + 1
      val aMat = symRepOverF (alg, d, x)
      val aTau = Vector.map (fn row => Vector.map (fn e => Nf.galoisApply (k, tauAuto, e)) row) aMat
      val oK = Nf.one k
      val wK = Nf.fromCoords (Vector.fromList [r0, r1])
      val wTau = Nf.galoisApply (k, tauAuto, wK)
      (* Basis index mapping:
         0 .. m-1: diagonal (a, a)
         m + 2*pairIdx:     (a, b) sym  (E_{a,b} + E_{b,a})
         m + 2*pairIdx + 1: (a, b) anti (w*E_{a,b} + tau(w)*E_{b,a}) *)
      val pairs = List.concat (List.tabulate (m, fn a =>
        List.tabulate (m - a - 1, fn db => (a, a + 1 + db))))
      val nPairs = List.length pairs
      val pairVec = Vector.fromList pairs
      val repDim = m * m
      (* Evaluate A * X * (A^tau)^T for a basis matrix X *)
      fun applyToBasis (idx : int) : RatMat.t =
        let
          fun getX (p, q) : Nf.elt =
            if idx < m then
              if p = idx andalso q = idx then oK else Nf.zero k
            else
              let
                val pIdx = (idx - m) div 2
                val isW = ((idx - m) mod 2) = 1
                val (a, b) = Vector.sub (pairVec, pIdx)
              in
                if p = a andalso q = b then (if isW then wK else oK)
                else if p = b andalso q = a then (if isW then wTau else oK)
                else Nf.zero k
              end
          (* Y_{i, j} = sum_{p, q} A_{i,p} * X_{p,q} * (A^tau)_{j,q} *)
          fun evalY (i, j) : Nf.elt =
            if idx < m then
              Nf.eltMul (k, Vector.sub (Vector.sub (aMat, i), idx),
                            Vector.sub (Vector.sub (aTau, j), idx))
            else
              let
                val pIdx = (idx - m) div 2
                val isW = ((idx - m) mod 2) = 1
                val (a, b) = Vector.sub (pairVec, pIdx)
                val t1 = Nf.eltMul (k, Nf.eltMul (k, Vector.sub (Vector.sub (aMat, i), a),
                                                     if isW then wK else oK),
                                       Vector.sub (Vector.sub (aTau, j), b))
                val t2 = Nf.eltMul (k, Nf.eltMul (k, Vector.sub (Vector.sub (aMat, i), b),
                                                     if isW then wTau else oK),
                                       Vector.sub (Vector.sub (aTau, j), a))
              in
                Nf.eltAdd (k, t1, t2)
              end
          val _ = getX
          val col = Vector.tabulate (repDim, fn rowIdx =>
            if rowIdx < m then
              let val y = evalY (rowIdx, rowIdx) in
                Vector.sub (Nf.toCoords y, 0)
              end
            else
              let
                val pIdx = (rowIdx - m) div 2
                val isW = ((rowIdx - m) mod 2) = 1
                val (a, b) = Vector.sub (pairVec, pIdx)
                val y = evalY (a, b)
                val cs = Nf.toCoords y
              in
                if isW then Vector.sub (cs, 1) else Vector.sub (cs, 0)
              end)
        in
          RatMat.fromRows (Vector.fromList [col])
        end
      val cols = Vector.tabulate (repDim, fn j => Vector.sub (RatMat.toRows (applyToBasis j), 0))
    in
      RatMat.transpose (RatMat.fromRows cols)
    end

  (* Build exact Q-matrix of x acting on Hom_F(F^{d2+1}, F^{d1+1}) via X |-> A1 * X * (A2^tau)^T,
     viewed over Q in the Z_K-basis (1, w) of real quadratic F (dim = 2*(d1+1)*(d2+1)) *)
  fun quadMixedRepQ (alg : QuatAlg.quat_nf, d1 : int, d2 : int, tauAuto : RatPoly.t, x : QuatAlg.elt_nf) : RatMat.t =
    let
      val k = QuatAlg.centerNf alg
      val m1 = d1 + 1
      val m2 = d2 + 1
      val a1 = symRepOverF (alg, d1, x)
      val a2 = symRepOverF (alg, d2, x)
      val a2Tau = Vector.map (fn row => Vector.map (fn e => Nf.galoisApply (k, tauAuto, e)) row) a2
      val oK = Nf.one k
      val wK = Nf.fromCoords (Vector.fromList [r0, r1])
      val repDim = 2 * m1 * m2
      fun colVec (jIdx : int) : Rational.t vector =
        let
          val cell = jIdx div 2
          val isW = (jIdx mod 2) = 1
          val p = cell div m2
          val q = cell mod m2
          val scl = if isW then wK else oK
        in
          Vector.tabulate (repDim, fn iIdx =>
            let
              val cellI = iIdx div 2
              val wantW = (iIdx mod 2) = 1
              val i = cellI div m2
              val j = cellI mod m2
              val y = Nf.eltMul (k, Nf.eltMul (k, Vector.sub (Vector.sub (a1, i), p), scl),
                                    Vector.sub (Vector.sub (a2Tau, j), q))
              val cs = Nf.toCoords y
            in
              if wantW then Vector.sub (cs, 1) else Vector.sub (cs, 0)
            end)
        end
      val cols = Vector.tabulate (repDim, colVec)
    in
      RatMat.transpose (RatMat.fromRows cols)
    end

  fun ratRepQ (alg : QuatAlg.quat_nf, d : int, x : QuatAlg.elt_nf) : RatMat.t =
    let
      val matF = symRepOverF (alg, d, x)
    in
      RatMat.fromRows (Vector.map (fn row =>
        Vector.map (fn e => Vector.sub (Nf.toCoords e, 0)) row) matF)
    end

  (* Collect all representatives of O_R(I)^* / O_F^* for a definite order ord *)
  fun orderUnitCosetReps (bnf : Bnf.t, ord : QuatAlg.order_nf) : QuatAlg.elt_nf list =
    let
      val alg = QuatAlg.orderAlgNf ord
      val k = QuatAlg.centerNf alg
      val n = Nf.degree k
      val normOne = QuatAlg.unitGroupNormOneNf ord
      val m1 = nfFromInt (k, IntInf.fromInt ~1)
      val uGens = Vector.fromList (m1 :: Bnf.fundUnits bnf)
      val m = Vector.length uGens
      val f2 = #field RingCtx.gf2FiniteFieldCtx
      val signMat = Vector.tabulate (m, fn j =>
        let val sg = Nf.eltSign (k, Vector.sub (uGens, j)) in
          Vector.tabulate (n, fn i => Vector.sub (sg, i) < 0)
        end)
      val ker = MatCtx.ker f2 signMat
      fun evalBitVec bv =
        let
          fun go (j, acc) =
            if j >= m then acc
            else if Vector.sub (bv, j) then go (j + 1, Nf.eltMul (k, acc, Vector.sub (uGens, j)))
            else go (j + 1, acc)
        in
          go (0, Nf.one k)
        end
      val basisUnits = List.tabulate (Vector.length ker, fn r => evalBitVec (Vector.sub (ker, r)))
      val posCosets = List.foldl (fn (u, acc) =>
        acc @ List.map (fn x => Nf.eltMul (k, x, u)) acc) [Nf.one k] basisUnits
      (* Build Z-basis of ord to search for units of norm v in posCosets *)
      val pm = QuatAlg.orderPseudoMatNf ord
      val rs = #rows pm
      val idls = #ideals pm
      val zBas = Vector.fromList (List.concat (List.tabulate (4, fn r =>
        let
          val vr = QuatAlg.fromCoordsNf (
            Vector.sub (Vector.sub (rs, r), 0),
            Vector.sub (Vector.sub (rs, r), 1),
            Vector.sub (Vector.sub (rs, r), 2),
            Vector.sub (Vector.sub (rs, r), 3))
          val (hM, den) = Ideal.toMatrix (Vector.sub (idls, r))
        in
          List.tabulate (n, fn col =>
            let
              val wk = Nf.fromCoords (Vector.tabulate (n, fn row =>
                Rational.make (IntMat.sub (hM, row, col), den)))
            in
              QuatAlg.scaleNf (alg, wk, vr)
            end)
        end)))
      val dimZ = Vector.length zBas
      fun eltFromZ coords =
        let
          fun go (i, acc) =
            if i >= dimZ then acc
            else
              let val ci = Vector.sub (coords, i) in
                if ci = i0 then go (i + 1, acc)
                else go (i + 1, QuatAlg.addNf (alg, acc, QuatAlg.scaleNf (alg, nfFromInt (k, ci), Vector.sub (zBas, i))))
              end
        in
          go (0, QuatAlg.zeroNf alg)
        end
      val bound = IntInf.fromInt (2 * n)
      val extraReps = List.mapPartial (fn v =>
        if v = Nf.one k then NONE
        else
          let
            val vInv = Nf.eltDiv (k, Nf.one k, v)
            val gram = IntMat.tabulate (dimZ, dimZ, fn (r, s) =>
              let
                val prod = QuatAlg.mulNf (alg, Vector.sub (zBas, r),
                             QuatAlg.conjugateNf (alg, Vector.sub (zBas, s)))
                val trQ = Nf.eltTrace (k, Nf.eltMul (k, vInv, QuatAlg.traceNf (alg, prod)))
              in
                Rational.num trQ
              end)
            val {vectors, ...} = Lattice.qfMinim {gram = gram, boundOpt = SOME bound, maxVecsOpt = SOME 1}
          in
            case vectors of
              [] => NONE
            | vec :: _ => SOME (eltFromZ vec)
          end) posCosets
    in
      normOne @ extraReps
    end

  (* Common fixed subspace {v : rho(u) * v = v for all u in units}, returned as colBasis (repDim x dimSub).
     Intersects iteratively one unit at a time to stay within repDim x repDim matrix sizes! *)
  fun fixedSubspaceColBasis (repDim : int, repFn : QuatAlg.elt_nf -> RatMat.t,
                             units : QuatAlg.elt_nf list) : RatMat.t =
    let
      val idM = RatMat.identity repDim
      fun step ([], curColB) = curColB
        | step (u :: us, curColB) =
            let val curD = RatMat.cols curColB in
              if curD = 0 then curColB
              else
                let
                  val diff = RatMat.subMat (repFn u, idM)
                  (* Solve (diff * curColB) * x = 0  <=>  x^T * (diff * curColB)^T = 0 *)
                  val prodT = RatMat.transpose (RatMat.mul (diff, curColB))
                  val kRows = RatMat.ker prodT
                in
                  if RatMat.rows kRows = 0 then
                    RatMat.fromRows (Vector.tabulate (repDim, fn _ => Vector.fromList []))
                  else
                    step (us, RatMat.mul (curColB, RatMat.transpose kRows))
                end
            end
    in
      step (units, idM)
    end

  (* ---- Subspace restriction (column-action: op * B^T = B^T * res) ---- *)

  fun restrictColAction (oper : string, basisRows : RatMat.t, opMat : RatMat.t) : RatMat.t =
    let
      val r = RatMat.rows basisRows
      val n = RatMat.cols basisRows
    in
      if RatMat.rows opMat <> n orelse RatMat.cols opMat <> n then
        MathError.raiseError (MathError.DimensionMismatch, oper,
          "operator dimensions do not match ambient space dimension")
      else if r = 0 then RatMat.identity 0
      else
        (* op * B^T = B^T * res  <=>  res^T * B = B * op^T *)
        let
          val rhs = RatMat.mul (basisRows, RatMat.transpose opMat)
        in
          case RatMat.inverseImage (basisRows, rhs) of
            SOME resT => RatMat.transpose resT
          | NONE =>
              MathError.raiseError (MathError.DimensionMismatch, oper,
                "subspace is not invariant under operator")
        end
    end

  (* ---- Space constructor ---- *)

  fun hilbertSpace {field = k, level = lev, weight = wt, budget} : t =
    let
      val d = Nf.degree k
      val (nReal, nCplx) = Nf.sign k
      val () =
        if nCplx <> 0 orelse nReal <> d orelse d < 1 then
          MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
            "base number field must be totally real")
        else if List.length wt <> d then
          MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
            "weight list length must equal field degree")
        else if not (List.all (fn w => w >= 2 andalso w mod 2 = 0) wt) then
          MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
            "weights must all be even integers >= 2")
        else ()
      val (numIdl, denIdl) = Ideal.numDen (k, lev)
      val () =
        if Ideal.norm (k, lev) = Rational.zero orelse Ideal.norm (k, denIdl) <> Rational.one then
          MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
            "level must be a nonzero integral ideal")
        else ()
      val bnf = Bnf.init {poly = Nf.pol k, prec = 64, tech = NONE}
      val levFacs = if numIdl = Ideal.fromInt (k, i1) then [] else Ideal.factor (k, numIdl)
      (* Indefinite-parity selection:
         - d even: unramified at all finite primes (D = (1)), eichlerLevel = level.
         - d odd: ramify at smallest-norm prime q || level (v_q(level) = 1), eichlerLevel = level / q. *)
      val (ramPrimes, eichlerLev, eichlerFacs) =
        if d mod 2 = 0 then ([], numIdl, levFacs)
        else
          let
            val exactOnes = List.filter (fn (_, e) => e = 1) levFacs
          in
            case exactOnes of
              [] =>
                MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
                  "odd-degree totally real field requires a prime exactly dividing level for definite Jacquet-Langlands")
            | first :: rest =>
                let
                  val (bestPr, _) = List.foldl (fn ((pr, e), (bp, be)) =>
                    if IntInf.< (primeNorm pr, primeNorm bp) then (pr, e) else (bp, be)) first rest
                  val remFacs = List.filter (fn (pr, _) => not (samePrime (k, pr, bestPr))) levFacs
                  val eLev = Ideal.divI (k, numIdl, Ideal.fromPrime (k, bestPr))
                in
                  ([bestPr], eLev, remFacs)
                end
          end
      val alg = QuatAlg.fromDiscNf (k, ramPrimes, List.tabulate (d, fn i => i))
      val omax = QuatAlg.maximalOrderNf alg
      (* Build local Eichler orders explicitly so Atkin-Lehner shares the exact same local splitting! *)
      val localEichlerOrders = List.map (fn (pr, e) =>
        let
          val peIdl = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)
          val oPe = QuatAlg.eichlerOrderNf (omax, peIdl)
        in
          (pr, e, oPe)
        end) eichlerFacs
      val ord = List.foldl (fn ((_, _, oPe), acc) =>
        QuatAlg.orderIntersectionNf (acc, oPe)) omax localEichlerOrders
      val massVal = computeEichlerMass (bnf, ord, ramPrimes)
      val allClasses = enumerateLeftIdealClasses (bnf, ord, massVal, budget)
      val allClassCount = List.length allClasses
      val allUnitIndices = Vector.fromList (List.map #2 allClasses)
      val orbits = groupCentralOrbits (bnf, allClasses)
      val orbitReps = Vector.fromList (List.map #1 orbits)
      val orbitWeights = Vector.fromList (List.map #2 orbits)
      val hOrb = Vector.length orbitReps
      val isParallelTwo = List.all (fn w => w = 2) wt

      val (mode, totalDim, eisenBasis, cuspBasis) =
        if isParallelTwo then
          let
            (* Narrow-class fibers of nrd : Cls_L(O)/Cl(F) -> Cl^+(F)/Cl(F)^2 give the Eisenstein space *)
            val nrdVec = Vector.map QuatAlg.idealNormNf orbitReps
            val cl = Bnf.classGroup bnf
            val hF = AbelianGroup.order (#group cl)
            val clSqReps =
              if hF = i1 then [Ideal.fromInt (k, i1)]
              else
                let
                  val clGens = #gens cl
                  val inverts = AbelianGroup.invariants (#group cl)
                  fun enumSq ([], []) = [Ideal.fromInt (k, i1)]
                    | enumSq (g :: gs, ordG :: ords) =
                        let
                          val tails = enumSq (gs, ords)
                          val g2 = Ideal.mul (k, g, g)
                          val oInt = IntInf.toInt ordG
                          fun pows (e, cur, acc) =
                            if e >= oInt then acc
                            else pows (e + 1, Ideal.mul (k, cur, g2),
                                       acc @ List.map (fn t => Ideal.mul (k, cur, t)) tails)
                        in
                          pows (0, Ideal.fromInt (k, i1), [])
                        end
                    | enumSq _ = [Ideal.fromInt (k, i1)]
                in
                  enumSq (clGens, inverts)
                end
            fun sameNarrowFiber (i : int, j : int) : bool =
              let val ratio = Ideal.divI (k, Vector.sub (nrdVec, i), Vector.sub (nrdVec, j)) in
                List.exists (fn a2 => isTotallyPositivePrincipal (bnf, Ideal.mul (k, ratio, a2))) clSqReps
              end
            fun buildFibers (i : int, fibers : int list list) : int list list =
              if i >= hOrb then List.rev fibers
              else
                let
                  fun insert [] = [[i]]
                    | insert (f :: fs) =
                        if sameNarrowFiber (i, hd f) then (i :: f) :: fs
                        else f :: insert fs
                in
                  buildFibers (i + 1, insert fibers)
                end
            val fibers = buildFibers (0, [])
            val eisenRows = Vector.fromList (List.map (fn fib =>
              Vector.tabulate (hOrb, fn j =>
                if List.exists (fn x => x = j) fib then r1 else r0)) fibers)
            val eMat = RatMat.fromRows eisenRows
            (* W-orthogonal complement: {v : v * W * e^T = 0 for all e in eisen} *)
            val wET = RatMat.fromRows (Vector.tabulate (hOrb, fn i =>
              let val wi = Vector.sub (orbitWeights, i) in
                Vector.tabulate (RatMat.rows eMat, fn fIdx =>
                  Rational.* (wi, RatMat.sub (eMat, fIdx, i)))
              end))
            val cMat = RatMat.ker wET
          in
            (ParallelTwo, hOrb, eMat, cMat)
          end
        else if d = 2 then
          let
            val k1 = List.nth (wt, 0)
            val k2 = List.nth (wt, 1)
            val d1 = k1 - 2
            val d2 = k2 - 2
            val autos = Nf.galoisConj k
            val idPoly = RatPoly.x
            val tauAuto =
              case List.find (fn p => p <> idPoly) autos of
                SOME a => a
              | NONE => MathError.raiseError (MathError.Domain, "HilbertMF.hilbertSpace",
                          "failed to locate nontrivial Galois automorphism of real quadratic field")
          in
            if k1 = k2 then
              let
                val repDim = (d1 + 1) * (d1 + 1)
                fun repFn x = quadParallelRepQ (alg, d1, tauAuto, x)
                fun buildBlocks (i, off, acc) =
                  if i >= hOrb then (Vector.fromList (List.rev acc), off)
                  else
                    let
                      val rOrd = QuatAlg.rightOrderNf (Vector.sub (orbitReps, i))
                      val units = orderUnitCosetReps (bnf, rOrd)
                      val colB = fixedSubspaceColBasis (repDim, repFn, units)
                      val dimB = RatMat.cols colB
                    in
                      buildBlocks (i + 1, off + dimB,
                        {offset = off, dimBlock = dimB, colBasis = colB} :: acc)
                    end
                val (blocks, totD) = buildBlocks (0, 0, [])
                val eMat = RatMat.fromRows (Vector.fromList [])
                val cMat = RatMat.identity totD
              in
                (HigherQuadParallel {halfD = d1 div 2, repDim = repDim, tauAuto = tauAuto, blocks = blocks},
                 totD, eMat, cMat)
              end
            else
              let
                val repDim = 2 * (d1 + 1) * (d2 + 1)
                fun repFn x = quadMixedRepQ (alg, d1, d2, tauAuto, x)
                fun buildBlocks (i, off, acc) =
                  if i >= hOrb then (Vector.fromList (List.rev acc), off)
                  else
                    let
                      val rOrd = QuatAlg.rightOrderNf (Vector.sub (orbitReps, i))
                      val units = orderUnitCosetReps (bnf, rOrd)
                      val colB = fixedSubspaceColBasis (repDim, repFn, units)
                      val dimB = RatMat.cols colB
                    in
                      buildBlocks (i + 1, off + dimB,
                        {offset = off, dimBlock = dimB, colBasis = colB} :: acc)
                    end
                val (blocks, totD) = buildBlocks (0, 0, [])
                val eMat = RatMat.fromRows (Vector.fromList [])
                val cMat = RatMat.identity totD
              in
                (HigherQuadMixed {halfD1 = d1 div 2, halfD2 = d2 div 2, repDim = repDim,
                                  tauAuto = tauAuto, blocks = blocks},
                 totD, eMat, cMat)
              end
          end
        else if d = 1 then
          let
            val k1 = List.nth (wt, 0)
            val d1 = k1 - 2
            val repDim = d1 + 1
            fun repFn x = ratRepQ (alg, d1, x)
            fun buildBlocks (i, off, acc) =
              if i >= hOrb then (Vector.fromList (List.rev acc), off)
              else
                let
                  val rOrd = QuatAlg.rightOrderNf (Vector.sub (orbitReps, i))
                  val units = orderUnitCosetReps (bnf, rOrd)
                  val colB = fixedSubspaceColBasis (repDim, repFn, units)
                  val dimB = RatMat.cols colB
                in
                  buildBlocks (i + 1, off + dimB,
                    {offset = off, dimBlock = dimB, colBasis = colB} :: acc)
                end
            val (blocks, totD) = buildBlocks (0, 0, [])
            val eMat = RatMat.fromRows (Vector.fromList [])
            val cMat = RatMat.identity totD
          in
            (HigherRat {halfD = d1 div 2, repDim = repDim, blocks = blocks}, totD, eMat, cMat)
          end
        else
          MathError.raiseError (MathError.Unsupported, "HilbertMF.hilbertSpace",
            "higher non-parallel/degree >= 3 weights currently supported for parallel weight [2, ..., 2] or degree <= 2")
    in
      {
        fld = k,
        bnf = bnf,
        lev = numIdl,
        eichlerLev = eichlerLev,
        wt = wt,
        alg = alg,
        omax = omax,
        ord = ord,
        localEichlerOrders = localEichlerOrders,
        allClassCount = allClassCount,
        allUnitIndices = allUnitIndices,
        orbitReps = orbitReps,
        orbitWeights = orbitWeights,
        massVal = massVal,
        mode = mode,
        totalDim = totalDim,
        eisenBasis = eisenBasis,
        cuspBasis = cuspBasis,
        budget = budget
      }
    end

  (* ---- Accessors ---- *)

  fun field (sp : t) : Nf.t = #fld sp
  fun level (sp : t) : Ideal.t = #lev sp
  fun weight (sp : t) : int list = #wt sp
  fun dimension (sp : t) : int = #totalDim sp
  fun cuspidalDimension (sp : t) : int = RatMat.rows (#cuspBasis sp)
  fun quaternionAlgebra (sp : t) : QuatAlg.quat_nf = #alg sp
  fun order (sp : t) : QuatAlg.order_nf = #ord sp
  fun leftIdealClassCount (sp : t) : int = #allClassCount sp
  fun unitIndices (sp : t) : int vector = #allUnitIndices sp
  fun mass (sp : t) : Rational.t = #massVal sp
  fun eisensteinSubspace (sp : t) : RatMat.t = #eisenBasis sp
  fun cuspidalSubspace (sp : t) : RatMat.t = #cuspBasis sp

  fun restrictOperator (sp : t, basisMat : RatMat.t, opMat : RatMat.t) : RatMat.t =
    let
      val d = #totalDim sp
      val () =
        if RatMat.cols basisMat <> d then
          MathError.raiseError (MathError.DimensionMismatch, "HilbertMF.restrictOperator",
            "basis matrix column count does not match space dimension")
        else ()
    in
      restrictColAction ("HilbertMF.restrictOperator", basisMat, opMat)
    end

  (* ---- Higher-weight block operator assembly ---- *)

  fun assembleBlockOp (totalD : int, blocks : weight_block vector,
                       repDim : int, repFn : QuatAlg.elt_nf -> RatMat.t,
                       scaleFactor : Rational.t,
                       edgesPerRow : int -> (int * QuatAlg.elt_nf) list) : RatMat.t =
    if totalD = 0 then RatMat.identity 0
    else
      let
        val h = Vector.length blocks
        val zeroR = RatMat.fromRows (Vector.tabulate (repDim, fn _ => Vector.tabulate (repDim, fn _ => r0)))
        val outArr = Array.tabulate (totalD, fn _ => Array.array (totalD, r0))
        fun processI i =
          if i >= h then ()
          else
            let
              val bi = Vector.sub (blocks, i)
              val oi = #offset bi
              val di = #dimBlock bi
            in
              if di = 0 then processI (i + 1)
              else
                let
                  val edges = edgesPerRow i
                  (* Group edges by target j *)
                  val sumsJ = Array.array (h, zeroR)
                  val hasJ = Array.array (h, false)
                  val () = List.app (fn (j, alpha) =>
                    let
                      val mA = repFn alpha
                      val mInv =
                        case RatMat.invOpt mA of
                          SOME inv => inv
                        | NONE => MathError.raiseError (MathError.Singular, "HilbertMF.heckeOperator",
                                    "non-invertible algebraic representation matrix")
                    in
                      Array.update (sumsJ, j, RatMat.add (Array.sub (sumsJ, j), mInv));
                      Array.update (hasJ, j, true)
                    end) edges
                  fun fillJ j =
                    if j >= h then ()
                    else
                      let
                        val bj = Vector.sub (blocks, j)
                        val oj = #offset bj
                        val dj = #dimBlock bj
                      in
                        if dj = 0 orelse not (Array.sub (hasJ, j)) then fillJ (j + 1)
                        else
                          let
                            val sMat = RatMat.scale (scaleFactor, Array.sub (sumsJ, j))
                            (* Solve C_i * X = sMat * C_j  <=>  X^T * C_i^T = C_j^T * sMat^T *)
                            val rhs = RatMat.mul (sMat, #colBasis bj)
                            val xMat =
                              case RatMat.inverseImage (RatMat.transpose (#colBasis bi), RatMat.transpose rhs) of
                                SOME xT => RatMat.transpose xT
                              | NONE =>
                                  MathError.raiseError (MathError.Domain, "HilbertMF.heckeOperator",
                                    "operator did not preserve unit-invariant higher-weight subspace")
                            fun copyR r =
                              if r >= di then ()
                              else
                                let
                                  val rowArr = Array.sub (outArr, oi + r)
                                  fun copyC c =
                                    if c >= dj then ()
                                    else (Array.update (rowArr, oj + c, RatMat.sub (xMat, r, c)); copyC (c + 1))
                                in
                                  copyC 0; copyR (r + 1)
                                end
                          in
                            copyR 0; fillJ (j + 1)
                          end
                      end
                in
                  fillJ 0; processI (i + 1)
                end
            end
        val () = processI 0
      in
        RatMat.fromRows (Vector.tabulate (totalD, fn i => Array.vector (Array.sub (outArr, i))))
      end

  (* ---- Hecke operators T_p ---- *)

  fun heckeOperator (sp : t, primeIdeal : Ideal.t) : RatMat.t =
    let
      val k = #fld sp
      val pr =
        case Ideal.isMaximal (k, primeIdeal) of
          SOME p => p
        | NONE => MathError.raiseError (MathError.NotPrime, "HilbertMF.heckeOperator",
                    "ideal must be a nonzero prime ideal")
      val () =
        if Ideal.valAt (k, #lev sp, pr) > 0 then
          MathError.raiseError (MathError.Domain, "HilbertMF.heckeOperator",
            "prime ideal must not divide level")
        else ()
      val bnf = #bnf sp
      val reps = #orbitReps sp
      val h = Vector.length reps
      val np = primeNorm pr
      val () =
        if IntInf.> (np, IntInf.fromInt (#maxIters (#budget sp))) then
          MathError.raiseError (MathError.Budget, "HilbertMF.heckeOperator",
            "prime ideal norm exceeds budget")
        else ()
    in
      case #mode sp of
        ParallelTwo =>
          let
            val rows = Vector.tabulate (h, fn i =>
              let
                val nbrs = QuatAlg.pNeighborsNf (Vector.sub (reps, i), pr)
                val counts = Array.array (h, 0)
                val () = List.app (fn nb =>
                  let val (j, _) = matchOrbit (bnf, reps, nb) in
                    Array.update (counts, j, Array.sub (counts, j) + 1)
                  end) nbrs
              in
                Vector.tabulate (h, fn j => Rational.fromInt (Array.sub (counts, j)))
              end)
          in
            RatMat.fromRows rows
          end
      | HigherQuadParallel {halfD, repDim, tauAuto, blocks} =>
          let
            val scale = Rational.fromIntInf (powInf (np, halfD))
            fun repFn x = quadParallelRepQ (#alg sp, 2 * halfD, tauAuto, x)
            fun edges i =
              List.map (fn nb => matchOrbit (bnf, reps, nb))
                (QuatAlg.pNeighborsNf (Vector.sub (reps, i), pr))
          in
            assembleBlockOp (#totalDim sp, blocks, repDim, repFn, scale, edges)
          end
      | HigherQuadMixed {halfD1, halfD2, repDim, tauAuto, blocks} =>
          let
            val scale = Rational.fromIntInf (powInf (np, Int.max (halfD1, halfD2)))
            fun repFn x = quadMixedRepQ (#alg sp, 2 * halfD1, 2 * halfD2, tauAuto, x)
            fun edges i =
              List.map (fn nb => matchOrbit (bnf, reps, nb))
                (QuatAlg.pNeighborsNf (Vector.sub (reps, i), pr))
          in
            assembleBlockOp (#totalDim sp, blocks, repDim, repFn, scale, edges)
          end
      | HigherRat {halfD, repDim, blocks} =>
          let
            val scale = Rational.fromIntInf (powInf (np, halfD))
            fun repFn x = ratRepQ (#alg sp, 2 * halfD, x)
            fun edges i =
              List.map (fn nb => matchOrbit (bnf, reps, nb))
                (QuatAlg.pNeighborsNf (Vector.sub (reps, i), pr))
          in
            assembleBlockOp (#totalDim sp, blocks, repDim, repFn, scale, edges)
          end
    end

  (* ---- Atkin-Lehner involution W_p for p | level ---- *)

  fun buildRamifiedTwoSidedPrime (ord : QuatAlg.order_nf, pr : Nf.prime_ideal) : QuatAlg.ideal_nf =
    let
      val alg = QuatAlg.orderAlgNf ord
      val k = QuatAlg.centerNf alg
      val prIdl = Ideal.fromPrime (k, pr)
      val pm = QuatAlg.orderPseudoMatNf ord
      val rs = #rows pm
      val idls = #ideals pm
      val localBas = Vector.tabulate (4, fn r =>
        let
          val ar = Vector.sub (idls, r)
          val alpha = Ideal.coprime (k, Ideal.inv (k, ar), prIdl)
          val vr = QuatAlg.fromCoordsNf (
            Vector.sub (Vector.sub (rs, r), 0),
            Vector.sub (Vector.sub (rs, r), 1),
            Vector.sub (Vector.sub (rs, r), 2),
            Vector.sub (Vector.sub (rs, r), 3))
        in
          QuatAlg.scaleNf (alg, alpha, vr)
        end)
      val pOrd = scaleIdealByNfIdl (QuatAlg.idealFromOrderNf ord, prIdl)
      (* In a division algebra maximal order at pr, x in P iff v_pr(nrd(x)) >= 1.
         Search small linear combinations of localBas over F_pr for v_pr(nrd(x)) = 1. *)
      val mp = Nf.modPrInit (k, pr)
      val pInt = IntInf.toInt (#p pr)
      val fDeg = #f pr
      val ff = FiniteField.init (#p pr, fDeg)
      fun smallLifts () : Nf.elt list =
        if fDeg = 1 then
          List.tabulate (Int.min (pInt, 29), fn c => nfFromInt (k, IntInf.fromInt c))
        else
          let
            val z = Nf.zero k
            val o1 = Nf.one k
            val gen = Nf.modPrLift (k, FiniteField.fromCoeffs (ff, Vector.fromList [i0, i1]), mp)
          in
            [z, o1, gen, Nf.eltAdd (k, o1, gen)]
          end
      val lifts = smallLifts ()
      fun tryElt (x : QuatAlg.elt_nf) : QuatAlg.ideal_nf option =
        let val nrm = QuatAlg.normNf (alg, x) in
          case Nf.eltVal (k, nrm, pr) of
            SOME 1 =>
              let
                val ox = QuatAlg.idealFromGensNf (ord, [x])
                val cand = QuatAlg.idealAddNf (pOrd, ox)
              in
                if Ideal.valAt (k, QuatAlg.idealNormNf cand, pr) = 1 then SOME cand
                else NONE
              end
          | _ => NONE
        end
      val b0 = Vector.sub (localBas, 0)
      val b1 = Vector.sub (localBas, 1)
      val b2 = Vector.sub (localBas, 2)
      val b3 = Vector.sub (localBas, 3)
      fun search4 [] = NONE
        | search4 (c0 :: r0s) =
            let
              fun s1 [] = search4 r0s
                | s1 (c1 :: r1s) =
                    let
                      fun s2 [] = s1 r1s
                        | s2 (c2 :: r2s) =
                            let
                              fun s3 [] = s2 r2s
                                | s3 (c3 :: r3s) =
                                    let
                                      val x = QuatAlg.addNf (alg,
                                        QuatAlg.addNf (alg, QuatAlg.scaleNf (alg, c0, b0),
                                                            QuatAlg.scaleNf (alg, c1, b1)),
                                        QuatAlg.addNf (alg, QuatAlg.scaleNf (alg, c2, b2),
                                                            QuatAlg.scaleNf (alg, c3, b3)))
                                    in
                                      case tryElt x of
                                        SOME res => SOME res
                                      | NONE => s3 r3s
                                    end
                            in
                              s3 lifts
                            end
                    in
                      s2 lifts
                    end
            in
              s1 lifts
            end
    in
      case search4 lifts of
        SOME pTwo => pTwo
      | NONE =>
          MathError.raiseError (MathError.Domain, "HilbertMF.atkinLehner",
            "failed to construct ramified two-sided prime ideal")
    end

  fun buildAtkinLehnerIdeal (sp : t, pr : Nf.prime_ideal) : QuatAlg.ideal_nf =
    let
      val k = #fld sp
      val alg = #alg sp
      val dAlg = QuatAlg.discriminantNf alg
    in
      if Ideal.valAt (k, dAlg, pr) > 0 then
        buildRamifiedTwoSidedPrime (#ord sp, pr)
      else
        case List.find (fn (p0, _, _) => samePrime (k, p0, pr)) (#localEichlerOrders sp) of
          NONE =>
            MathError.raiseError (MathError.Domain, "HilbertMF.atkinLehner",
              "prime ideal does not divide level")
        | SOME (_, e, oPe) =>
            let
              val peIdl = Ideal.pow (k, Ideal.fromPrime (k, pr), IntInf.fromInt e)
              val omaxIdl = QuatAlg.idealFromOrderNf (#omax sp)
              val oPeIdl = QuatAlg.idealFromOrderNf oPe
              val jColon = QuatAlg.idealColonRightNf (oPeIdl, omaxIdl)
              val o2 = QuatAlg.rightOrderNf jColon
              val o2Idl = QuatAlg.idealFromOrderNf o2
              val w0 = QuatAlg.idealAddNf (scaleIdealByNfIdl (omaxIdl, peIdl),
                                           scaleIdealByNfIdl (o2Idl, peIdl))
            in
              QuatAlg.idealIntersectNf (w0, QuatAlg.idealFromOrderNf (#ord sp))
            end
    end

  fun atkinLehner (sp : t, primeIdeal : Ideal.t) : RatMat.t =
    let
      val k = #fld sp
      val pr =
        case Ideal.isMaximal (k, primeIdeal) of
          SOME p => p
        | NONE => MathError.raiseError (MathError.NotPrime, "HilbertMF.atkinLehner",
                    "ideal must be a nonzero prime ideal")
      val () =
        if Ideal.valAt (k, #lev sp, pr) = 0 then
          MathError.raiseError (MathError.Domain, "HilbertMF.atkinLehner",
            "prime ideal must divide level")
        else ()
      val wIdl = buildAtkinLehnerIdeal (sp, pr)
      val bnf = #bnf sp
      val reps = #orbitReps sp
      val h = Vector.length reps
    in
      case #mode sp of
        ParallelTwo =>
          let
            val rows = Vector.tabulate (h, fn i =>
              let
                val img = QuatAlg.idealMulNf (wIdl, Vector.sub (reps, i))
                val (j, _) = matchOrbit (bnf, reps, img)
              in
                Vector.tabulate (h, fn c => if c = j then r1 else r0)
              end)
          in
            RatMat.fromRows rows
          end
      | HigherQuadParallel {halfD, repDim, tauAuto, blocks} =>
          let
            fun repFn x = quadParallelRepQ (#alg sp, 2 * halfD, tauAuto, x)
            fun edges i = [matchOrbit (bnf, reps, QuatAlg.idealMulNf (wIdl, Vector.sub (reps, i)))]
          in
            assembleBlockOp (#totalDim sp, blocks, repDim, repFn, r1, edges)
          end
      | HigherQuadMixed {halfD1, halfD2, repDim, tauAuto, blocks} =>
          let
            fun repFn x = quadMixedRepQ (#alg sp, 2 * halfD1, 2 * halfD2, tauAuto, x)
            fun edges i = [matchOrbit (bnf, reps, QuatAlg.idealMulNf (wIdl, Vector.sub (reps, i)))]
          in
            assembleBlockOp (#totalDim sp, blocks, repDim, repFn, r1, edges)
          end
      | HigherRat {halfD, repDim, blocks} =>
          let
            fun repFn x = ratRepQ (#alg sp, 2 * halfD, x)
            fun edges i = [matchOrbit (bnf, reps, QuatAlg.idealMulNf (wIdl, Vector.sub (reps, i)))]
          in
            assembleBlockOp (#totalDim sp, blocks, repDim, repFn, r1, edges)
          end
    end

  (* ---- Hecke newform decomposition ---- *)

  fun evalPolyMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val deg = RatPoly.degree p
    in
      if n = 0 then a
      else if deg < 0 then RatMat.scale (r0, a)
      else
        let
          val idN = RatMat.identity n
          fun loop (k, acc) =
            if k < 0 then acc
            else
              let
                val ck = RatPoly.coeff (p, k)
                val acc' = RatMat.add (RatMat.mul (acc, a), RatMat.scale (ck, idN))
              in
                loop (k - 1, acc')
              end
        in
          loop (deg - 1, RatMat.scale (RatPoly.coeff (p, deg), idN))
        end
    end

  fun powMat (a : RatMat.t, e : int) : RatMat.t =
    if e <= 1 then a
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then RatMat.mul (acc, base) else acc
            in go (RatMat.mul (base, base), k div 2, acc') end
      in
        go (a, e, RatMat.identity (RatMat.rows a))
      end

  fun splitSubspaceByOp (subBasis : RatMat.t, opMat : RatMat.t) : RatMat.t list =
    let
      val d = RatMat.rows subBasis
    in
      if d <= 1 then [subBasis]
      else
        let
          val a = restrictColAction ("HilbertMF.newformDecomposition", subBasis, opMat)
          val cp = RatMat.charPoly a
          val (_, facs) = PolyFactor.factorRatPoly cp
        in
          if List.length facs <= 1 then [subBasis]
          else
            List.mapPartial (fn (f, e) =>
              let
                val fa = powMat (evalPolyMat (f, a), e)
                (* Column kernel of fa = left kernel of fa^T *)
                val kerRows = RatMat.ker (RatMat.transpose fa)
              in
                if RatMat.rows kerRows = 0 then NONE
                else SOME (RatMat.mul (kerRows, subBasis))
              end) facs
        end
    end

  fun newformDecomposition (sp : t, primes : Ideal.t list) : newform list =
    let
      val cBas = #cuspBasis sp
    in
      if RatMat.rows cBas = 0 then []
      else
        let
          val ops = List.map (fn pIdl => heckeOperator (sp, pIdl)) primes
          val subs = List.foldl (fn (opM, curSubs) =>
            List.concat (List.map (fn u => splitSubspaceByOp (u, opM)) curSubs)) [cBas] ops
          fun mkNewform (u : RatMat.t) : newform =
            let
              val dimU = RatMat.rows u
              fun minP (pIdl : Ideal.t) : RatPoly.t =
                let
                  val tp = heckeOperator (sp, pIdl)
                  val a = restrictColAction ("HilbertMF.newformMinPoly", u, tp)
                in
                  RatPoly.makeMonic (RatMat.minPoly a)
                end
              fun eig (pIdl : Ideal.t) : Rational.t option =
                let val mp = minP pIdl in
                  if RatPoly.degree mp = 1 then
                    SOME (Rational.~ (RatPoly.coeff (mp, 0)))
                  else NONE
                end
            in
              {dimension = dimU, basis = u, eigenvalue = eig, minPoly = minP}
            end
        in
          List.map mkNewform subs
        end
    end
end
