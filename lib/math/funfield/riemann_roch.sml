(* Hess's Riemann-Roch algorithm for algebraic function fields: computing
   Riemann-Roch spaces `L(D)` via Paulus-Hess ideal lattice reduction over
   `K[x]` and `O_{F,oo}`, explicit `MathMap.hom` embeddings `K^l(D) -> F`,
   index of speciality, gap numbers, Weierstrass places via Hasse-Schmidt
   Wronskians, holomorphic differentials, divisor reduction, principal divisor
   testing, and function field automorphisms.

   Implements: RIEMANN_ROCH *)

structure RiemannRoch :> RIEMANN_ROCH =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField
  structure O = FunOrder
  structure P = Places
  structure D = Divisor

  type 'a rr_space = {
    divisor : 'a D.divisor,
    dim : int,
    basis : 'a F.elt vector,
    map : ('a vector, 'a F.elt) MathMap.hom
  }

  type 'a diff_space = {
    divisor : 'a D.divisor,
    dim : int,
    basis : 'a D.differential vector,
    map : ('a vector, 'a D.differential) MathMap.hom
  }

  type 'a field_auto = {
    field : 'a F.field,
    xImage : 'a F.elt,
    yImage : 'a F.elt,
    hom : ('a F.elt, 'a F.elt) MathMap.hom
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Budget and sanity helpers ---- *)

  fun checkRRDim (bdg : FunFieldBudget.t, oper : string, dim : int) : unit =
    if dim < 0 orelse dim > #maxRiemannRochDim bdg then
      MathError.raiseError
        (MathError.Budget, oper,
         "Riemann-Roch dimension " ^ Int.toString dim
         ^ " exceeds budget (0.." ^ Int.toString (#maxRiemannRochDim bdg) ^ ")")
    else ()

  fun requireSeparable (oper : string, fld : 'a F.field) : unit =
    if not (F.isSeparable fld) then
      MathError.raiseError (MathError.Unsupported, oper,
        "operation requires a separable function field over K(x)")
    else ()

  (* ---- Hess's Riemann-Roch ideal-lattice reduction ---- *)

  (* Build fractional ideals I_fin = prod_{P fin} p_P^(-v_P(D)) and
     I_inf = prod_{P inf} p_P^(-v_P(D)), form change-of-basis matrix T(x)
     expressing I_fin's K[x]-basis in I_inf's K[1/x]-basis, and apply
     Paulus-Hess row reduction at infinity to obtain a reduced K[x]-basis
     w_0, ..., w_{n-1} of I_fin with degrees d_0, ..., d_{n-1} at infinity. *)
  fun hessReduce (d : 'a D.divisor)
        : {degs : int vector,
           dim : int,
           redBasis : 'a F.elt vector} =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.riemannRochSpace", fld)
      val bdg = F.budget fld
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val ktCtx = F.baseRatFuncCtx fld
      val ktR = #ring ktCtx
      val n = F.degree fld
      (* Build finite ideal I_fin = prod p_P^(-k), reusing order attached to place when available *)
      val finTerms = D.toList (D.finitePart d)
      val ordFin =
        case finTerms of
          (pl, _) :: _ => P.order pl
        | [] => O.maximalOrderFinite fld
      val iFin =
        List.foldl (fn ((pl, k), acc) =>
          O.idealMul (acc, O.idealPow (P.primeIdeal pl, ~k)))
          (O.oneIdeal ordFin) finTerms

      (* Build infinite ideal I_inf = prod p_P^(-k), reusing order attached to place when available *)
      val infTerms = D.toList (D.infinitePart d)
      val ordInf =
        case infTerms of
          (pl, _) :: _ => P.order pl
        | [] => O.maximalOrderInfinite fld
      val iInf =
        List.foldl (fn ((pl, k), acc) =>
          O.idealMul (acc, O.idealPow (P.primeIdeal pl, ~k)))
          (O.oneIdeal ordInf) infTerms

      val finBasisElts = O.idealBasis iFin
      val hInf = O.idealHnf iInf
      val dInf = O.idealDenom iInf
      val mInfRF = Vector.map (Vector.map (fn p => RatFunc.make bCtx (p, dInf))) hInf
      val mInfInv =
        case MatCtx.invOpt ktCtx mInfRF of
          SOME invM => invM
        | NONE => MathError.raiseError (MathError.Singular, "RiemannRoch.riemannRochSpace",
            "infinite ideal basis matrix is singular")

      (* Row i of T(x) expresses finBasisElts[i] in idealBasis(iInf) over K(x) *)
      val initT : 'a RatFunc.rfrac MatCtx.mat =
        Vector.tabulate (n, fn i =>
          let
            val aI = Vector.sub (finBasisElts, i)
            val coordsOrdInfU = O.toOrderCoords (ordInf, aI)
            val coordsInfIdealU = C.vecMatMul ktR (coordsOrdInfU, mInfInv)
          in
            Vector.map (C.rfracInvertVar bCtx) coordsInfIdealU
          end)

      fun rowDegInf (row : 'a RatFunc.rfrac vector) : int option =
        Vector.foldl (fn (rf, acc) =>
          if C.rfracIsZero rf then acc
          else
            let val deg = ~ (C.rfracValAtInf rf) in
              case acc of
                NONE => SOME deg
              | SOME cur => SOME (Int.max (cur, deg))
            end) NONE row

      fun rowLeadInf (row : 'a RatFunc.rfrac vector, deg : int) : 'a vector =
        Vector.tabulate (n, fn j =>
          let val rf = Vector.sub (row, j) in
            if C.rfracIsZero rf then #zero r
            else if ~ (C.rfracValAtInf rf) = deg then C.polyLead r (RatFunc.numerator rf)
            else #zero r
          end)

      val idU = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then C.onePoly bCtx else C.emptyPoly ()))

      val maxSteps = Int.max (#maxOrderIters bdg * 4, #maxRiemannRochDim bdg * 8)

      fun reduceLoop (iter : int, tMat : 'a RatFunc.rfrac MatCtx.mat, uMat : 'a PolyCtx.poly MatCtx.mat) =
        if iter > maxSteps then
          MathError.raiseError (MathError.Budget, "RiemannRoch.riemannRochSpace",
            "Paulus-Hess lattice reduction exceeded iteration budget")
        else
          let
            val degs = Vector.tabulate (n, fn i =>
              case rowDegInf (Vector.sub (tMat, i)) of
                SOME deg => deg
              | NONE => MathError.raiseError (MathError.Singular, "RiemannRoch.riemannRochSpace",
                  "zero row encountered in Paulus-Hess reduction"))
            val leadMat = Vector.tabulate (n, fn i =>
              rowLeadInf (Vector.sub (tMat, i), Vector.sub (degs, i)))
            val ker = MatCtx.ker bCtx leadMat
          in
            if Vector.length ker = 0 then (degs, uMat)
            else
              let
                val cVec = Vector.sub (ker, 0)
                fun findMax (i, bestOpt) =
                  if i >= n then
                    (case bestOpt of
                       SOME k => k
                     | NONE => MathError.raiseError (MathError.Singular, "RiemannRoch.riemannRochSpace",
                         "zero kernel vector in Paulus-Hess reduction"))
                  else if #isZero r (Vector.sub (cVec, i)) then findMax (i + 1, bestOpt)
                  else
                    case bestOpt of
                      NONE => findMax (i + 1, SOME i)
                    | SOME bestK =>
                        if Vector.sub (degs, i) > Vector.sub (degs, bestK) then findMax (i + 1, SOME i)
                        else findMax (i + 1, bestOpt)
                val k = findMax (0, NONE)
                val dk = Vector.sub (degs, k)
                val invCk = #inv bCtx (Vector.sub (cVec, k))
                val newTRow =
                  Vector.tabulate (n, fn j =>
                    let
                      fun sumI (i, acc) =
                        if i >= n then acc
                        else if i = k orelse #isZero r (Vector.sub (cVec, i)) then sumI (i + 1, acc)
                        else
                          let
                            val ratio = #mul r (Vector.sub (cVec, i), invCk)
                            val shift = C.polyScale r (ratio, C.polyPow r (C.xPoly bCtx, dk - Vector.sub (degs, i)))
                            val term = RatFunc.mul bCtx (C.rfracFromPoly bCtx shift, Vector.sub (Vector.sub (tMat, i), j))
                          in
                            sumI (i + 1, RatFunc.add bCtx (acc, term))
                          end
                    in
                      sumI (0, Vector.sub (Vector.sub (tMat, k), j))
                    end)
                val newURow =
                  Vector.tabulate (n, fn j =>
                    let
                      fun sumI (i, acc) =
                        if i >= n then acc
                        else if i = k orelse #isZero r (Vector.sub (cVec, i)) then sumI (i + 1, acc)
                        else
                          let
                            val ratio = #mul r (Vector.sub (cVec, i), invCk)
                            val shift = C.polyScale r (ratio, C.polyPow r (C.xPoly bCtx, dk - Vector.sub (degs, i)))
                            val term = PolyCtx.mul r (shift, Vector.sub (Vector.sub (uMat, i), j))
                          in
                            sumI (i + 1, PolyCtx.add r (acc, term))
                          end
                    in
                      sumI (0, Vector.sub (Vector.sub (uMat, k), j))
                    end)
                val tNext = Vector.tabulate (n, fn i => if i = k then newTRow else Vector.sub (tMat, i))
                val uNext = Vector.tabulate (n, fn i => if i = k then newURow else Vector.sub (uMat, i))
              in
                reduceLoop (iter + 1, tNext, uNext)
              end
          end

      val (finalDegs, finalU) = reduceLoop (0, initT, idU)
      val dim =
        Vector.foldl (fn (di, acc) => if di <= 0 then acc + (1 - di) else acc) 0 finalDegs
      val () = checkRRDim (bdg, "RiemannRoch.riemannRochSpace", dim)
      val redBasis =
        Vector.tabulate (n, fn i =>
          let
            val uRow = Vector.sub (finalU, i)
            fun sumR (j, acc) =
              if j >= n then acc
              else
                let val uij = Vector.sub (uRow, j) in
                  if C.polyIsZero uij then sumR (j + 1, acc)
                  else sumR (j + 1, F.add (fld, acc, F.mul (fld, F.fromBasePoly (fld, uij), Vector.sub (finBasisElts, j))))
                end
          in
            sumR (0, F.zero fld)
          end)
    in
      {degs = finalDegs, dim = dim, redBasis = redBasis}
    end

  fun makeEmptyRR (d : 'a D.divisor) : 'a rr_space =
    let
      val fld = D.field d
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      fun applyFn (v : 'a vector) : 'a F.elt =
        if Vector.length v <> 0 then
          MathError.raiseError (MathError.DimensionMismatch, "RiemannRoch.map.apply",
            "expected length-0 coordinate vector for zero Riemann-Roch space")
        else F.zero fld
      fun preFn (a : 'a F.elt) : 'a vector option =
        if F.isZero (fld, a) then SOME (Vector.fromList []) else NONE
      val mp = MathMap.totalMap {
        domainName = #name r ^ "^0",
        codomainName = #name (#ring (F.fieldCtx fld)),
        apply = applyFn,
        preimageOpt = SOME preFn
      }
      val hm = MathMap.makeHom {
        kind = MathMap.ModuleHom,
        map = mp,
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME false,
        kernelGensOpt = SOME [],
        imageGensOpt = SOME []
      }
    in
      {divisor = d, dim = 0, basis = Vector.fromList [], map = hm}
    end

  fun riemannRochSpace (d : 'a D.divisor) : 'a rr_space =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.riemannRochSpace", fld)
    in
      if D.degree d < 0 then makeEmptyRR d
      else
        let
          val bCtx = F.baseCtx fld
          val r = #ring bCtx
          val ktCtx = F.baseRatFuncCtx fld
          val ktR = #ring ktCtx
          val n = F.degree fld
          val {degs, dim, redBasis} = hessReduce d
        in
          if dim = 0 then makeEmptyRR d
          else
            let
              val xElt = F.baseGen fld
              (* Expand K-basis {x^m * w_i : d_i <= 0, 0 <= m <= -d_i} *)
              fun collectBasis (i, acc) =
                if i >= n then Vector.fromList (List.rev acc)
                else
                  let val di = Vector.sub (degs, i) in
                    if di > 0 then collectBasis (i + 1, acc)
                    else
                      let
                        val wi = Vector.sub (redBasis, i)
                        fun addPows (m, cur, a) =
                          if m > ~di then a
                          else addPows (m + 1, F.mul (fld, cur, xElt), cur :: a)
                      in
                        collectBasis (i + 1, addPows (0, wi, acc))
                      end
                  end
              val basisVec = collectBasis (0, [])
              (* Invert redBasis in power basis 1, y, ..., y^(n-1) over K(x) for exact O(n^3) preimage *)
              val redMat = Vector.map (fn w => F.toCoeffs (fld, w)) redBasis
              val redInv =
                case MatCtx.invOpt ktCtx redMat of
                  SOME invM => invM
                | NONE => MathError.raiseError (MathError.Singular, "RiemannRoch.riemannRochSpace",
                    "reduced basis matrix is singular")
              fun applyFn (cs : 'a vector) : 'a F.elt =
                if Vector.length cs <> dim then
                  MathError.raiseError (MathError.DimensionMismatch, "RiemannRoch.map.apply",
                    "coordinate vector length does not match Riemann-Roch dimension")
                else
                  let
                    fun loop (i, acc) =
                      if i >= dim then acc
                      else
                        let val ci = Vector.sub (cs, i) in
                          if #isZero r ci then loop (i + 1, acc)
                          else loop (i + 1, F.add (fld, acc, F.mul (fld, F.fromBase (fld, ci), Vector.sub (basisVec, i))))
                        end
                  in
                    loop (0, F.zero fld)
                  end
              fun preFn (a : 'a F.elt) : 'a vector option =
                if F.isZero (fld, a) then SOME (Vector.tabulate (dim, fn _ => #zero r))
                else
                  let
                    val wCoords = C.vecMatMul ktR (F.toCoeffs (fld, a), redInv)
                    fun extract (i, accRev) =
                      if i >= n then SOME (Vector.fromList (List.rev accRev))
                      else
                        let
                          val di = Vector.sub (degs, i)
                          val rf = Vector.sub (wCoords, i)
                        in
                          if C.rfracIsZero rf then
                            if di > 0 then extract (i + 1, accRev)
                            else
                              let
                                fun padZeros (m, aRev) =
                                  if m > ~di then aRev else padZeros (m + 1, #zero r :: aRev)
                              in
                                extract (i + 1, padZeros (0, accRev))
                              end
                          else
                            let val den = RatFunc.denominator rf in
                              if PolyCtx.degree den <> 0 then NONE
                              else if di > 0 then NONE
                              else
                                let
                                  val num = C.polyScale r (#inv bCtx (Vector.sub (den, 0)), RatFunc.numerator rf)
                                  val degN = PolyCtx.degree num
                                in
                                  if degN > ~di then NONE
                                  else
                                    let
                                      val lenN = Vector.length num
                                      fun pushCoeffs (m, aRev) =
                                        if m > ~di then aRev
                                        else
                                          let val cm = if m < lenN then Vector.sub (num, m) else #zero r in
                                            pushCoeffs (m + 1, cm :: aRev)
                                          end
                                    in
                                      extract (i + 1, pushCoeffs (0, accRev))
                                    end
                                end
                            end
                        end
                  in
                    extract (0, [])
                  end
              val mp = MathMap.totalMap {
                domainName = #name r ^ "^" ^ Int.toString dim,
                codomainName = #name (#ring (F.fieldCtx fld)),
                apply = applyFn,
                preimageOpt = SOME preFn
              }
              val hm = MathMap.makeHom {
                kind = MathMap.ModuleHom,
                map = mp,
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME false,
                kernelGensOpt = SOME [],
                imageGensOpt = SOME (Vector.foldr (op ::) [] basisVec)
              }
            in
              {divisor = d, dim = dim, basis = basisVec, map = hm}
            end
        end
    end

  fun dimension (d : 'a D.divisor) : int =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.dimension", fld)
    in
      if D.degree d < 0 then 0
      else #dim (hessReduce d)
    end

  fun basis (d : 'a D.divisor) : 'a F.elt vector = #basis (riemannRochSpace d)

  fun indexOfSpeciality (d : 'a D.divisor) : int =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.indexOfSpeciality", fld)
      val kDiv = D.canonicalDivisor fld
    in
      dimension (D.sub (kDiv, d))
    end

  fun isSpecial (d : 'a D.divisor) : bool = indexOfSpeciality d > 0

  (* ---- Differentials Omega(D) ---- *)

  fun differentialSpace (d : 'a D.divisor) : 'a diff_space =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.differentialSpace", fld)
      val kDiv = D.canonicalDivisor fld
      val rr = riemannRochSpace (D.sub (kDiv, d))
      val diffBasis = Vector.map (fn a => D.differential (fld, a)) (#basis rr)
      val r = #ring (F.baseCtx fld)
      val mp = MathMap.totalMap {
        domainName = #name r ^ "^" ^ Int.toString (#dim rr),
        codomainName = "Omega(" ^ #name (#ring (F.fieldCtx fld)) ^ ")",
        apply = fn cs => D.differential (fld, MathMap.applyHom (#map rr, cs)),
        preimageOpt = SOME (fn w => MathMap.preimageHom (#map rr, D.differentialCoeff w))
      }
      val hm = MathMap.makeHom {
        kind = MathMap.ModuleHom,
        map = mp,
        isInjectiveOpt = SOME true,
        isSurjectiveOpt = SOME false,
        kernelGensOpt = SOME [],
        imageGensOpt = SOME (Vector.foldr (op ::) [] diffBasis)
      }
    in
      {divisor = d, dim = #dim rr, basis = diffBasis, map = hm}
    end

  fun holomorphicDifferentials (fld : 'a F.field) : 'a diff_space =
    differentialSpace (D.zero fld)

  (* Extract a basis of Omega(0) of exact size g over the exact constant field K_tilde. *)
  fun holomorphicBasisOverExactConst (fld : 'a F.field) : 'a F.elt vector =
    let
      val g = F.genus fld
    in
      if g <= 0 then Vector.fromList []
      else
        let
          val cDeg = F.exactConstantDegree fld
          val hol = holomorphicDifferentials fld
          val coeffsAll = Vector.map D.differentialCoeff (#basis hol)
        in
          if cDeg = 1 then coeffsAll
          else
            let
              (* Pick g elements from coeffsAll that are K_tilde-linearly independent *)
              val cf = F.exactConstantField fld
              val cBasis = #basis cf
              val bCtx = F.baseCtx fld
              val ktCtx = F.baseRatFuncCtx fld
              (* Represent each element f in F as a vector of K-coordinates over a common basis,
                 or test K_tilde-dependence via checking if f lies in K_tilde-span of chosen elements. *)
              fun flattenElt (e : 'a F.elt) : 'a RatFunc.rfrac vector = F.toCoeffs (fld, e)
              (* Given chosen elements b_0, ..., b_{k-1}, their K_tilde-span over K has K-basis
                 {c_j * b_i}. Since K_tilde <= F, checking K-linear independence of {c_j * b_i}
                 inside F (as vectors over K via clearDenom + poly coefficients) is exact! *)
              fun isIndepOverK (vecs : 'a F.elt list) : bool =
                let
                  val rowsRF = Vector.fromList (List.map flattenElt vecs)
                  val (den, polyMat) = C.clearMatDenom bCtx rowsRF
                  val _ = den
                  val n = F.degree fld
                  val maxDeg =
                    Vector.foldl (fn (row, acc0) =>
                      Vector.foldl (fn (p, acc) => Int.max (acc, PolyCtx.degree p)) acc0 row) 0 polyMat
                  val colsPerEntry = maxDeg + 1
                  val numCols = n * colsPerEntry
                  val r = #ring bCtx
                  val kMat = Vector.map (fn row =>
                    Vector.tabulate (numCols, fn idx =>
                      let
                        val j = idx div colsPerEntry
                        val k = idx mod colsPerEntry
                        val p = Vector.sub (row, j)
                      in
                        if k < Vector.length p then Vector.sub (p, k) else #zero r
                      end)) polyMat
                in
                  MatCtx.rank bCtx kMat = Vector.length kMat
                end
              fun pick (idx, chosenRev, expandedK) =
                if List.length chosenRev >= g orelse idx >= Vector.length coeffsAll then
                  Vector.fromList (List.rev chosenRev)
                else
                  let
                    val cand = Vector.sub (coeffsAll, idx)
                    val candExpanded =
                      Vector.foldr (fn (cb, acc) => F.mul (fld, cb, cand) :: acc) [] cBasis
                  in
                    if isIndepOverK (candExpanded @ expandedK) then
                      pick (idx + 1, cand :: chosenRev, candExpanded @ expandedK)
                    else
                      pick (idx + 1, chosenRev, expandedK)
                  end
            in
              pick (0, [], [])
            end
        end
    end

  (* ---- Gap numbers and Weierstrass places ---- *)

  fun gapNumbers (pl : 'a P.place) : int list =
    let
      val fld = P.field pl
      val () = requireSeparable ("RiemannRoch.gapNumbers", fld)
      val g = F.genus fld
    in
      if g <= 0 then []
      else
        let
          val holCoeffs = holomorphicBasisOverExactConst fld
          val resCtx = P.residueFieldCtx pl
          val resR = #ring resCtx
          val xElt = F.baseGen fld
          val vdx = D.differentialValuation (D.differential (fld, F.one fld), pl)
          val vals = Vector.map (fn fi => P.valuation (pl, fi)) holCoeffs
          val minVal = Vector.foldl Int.min (Vector.sub (vals, 0)) vals
          val cols = 2 * g
          (* Expand x(t) to sufficient precision so x'(t) * f_i(t) is exact up to t^(2*g - 1) *)
          val vx = if F.isZero (fld, xElt) then 0 else P.valuation (pl, xElt)
          val precX = Int.max (2, (cols - minVal) - vx + 2)
          val xSer = P.expandAtPlace (pl, xElt, precX)
          val dxSer = PowerSeries.deriv resR xSer
          (* Build g x (2*g) matrix M_{i, k} = [t^k] (f_i(t) * dx/dt) over kappa(P) *)
          val mat =
            Vector.tabulate (g, fn i =>
              let
                val fi = Vector.sub (holCoeffs, i)
                val vi = Vector.sub (vals, i)
                val precF = Int.max (1, cols - (vi + vdx) + 1)
                val fSer = P.expandAtPlace (pl, fi, precF)
                val wSer = PowerSeries.mul resR (fSer, dxSer)
              in
                Vector.tabulate (cols, fn k => PowerSeries.coeff resR (wSer, k))
              end)
          val {pivots, ...} = MatCtx.echelonForm resCtx mat
        in
          Vector.foldr (fn (k, acc) => (k + 1) :: acc) [] pivots
        end
    end

  fun weierstrassWeight (pl : 'a P.place) : int =
    let
      val gaps = gapNumbers pl
      fun sumW ([], _, acc) = acc
        | sumW (n :: rest, i, acc) = sumW (rest, i + 1, acc + (n - i))
    in
      sumW (gaps, 1, 0)
    end

  fun isWeierstrassPlace (pl : 'a P.place) : bool = weierstrassWeight pl > 0

  (* ---- Hasse-Schmidt iterative derivations D_x^(k) in F[[T]] and Wronskian divisor ---- *)

  (* Taylor shift polynomial p(x + T) as a length-prec vector of coefficients in K[x]
     where entry k is (1/k!) * d^k p / dx^k computed with exact integer binomial coefficients
     (valid in ALL characteristics!). *)
  fun polyTaylorShift (bCtx : 'a RingCtx.field_ctx, p : 'a PolyCtx.poly, prec : int)
        : 'a PolyCtx.poly vector =
    let
      val r = #ring bCtx
      val degP = PolyCtx.degree p
      val maxK = Int.min (prec - 1, Int.max (0, degP))
      (* Build Pascal's triangle up to degP over K *)
      val binom =
        let
          val tbl = Array.tabulate (Int.max (1, degP + 1), fn _ => Array.array (maxK + 1, #zero r))
          fun fillN n =
            if n > degP then ()
            else
              let
                val row = Array.sub (tbl, n)
                val () = Array.update (row, 0, #one r)
                fun fillK k =
                  if k > maxK orelse k > n then ()
                  else
                    let
                      val prev = Array.sub (tbl, n - 1)
                      val v = #add r (Array.sub (prev, k - 1), Array.sub (prev, k))
                    in
                      Array.update (row, k, v);
                      fillK (k + 1)
                    end
              in
                if n > 0 then fillK 1 else ();
                fillN (n + 1)
              end
          val () = if degP >= 0 then fillN 0 else ()
        in
          tbl
        end
    in
      Vector.tabulate (prec, fn k =>
        if k > degP then C.emptyPoly ()
        else
          PolyCtx.normalize r (Vector.tabulate (degP - k + 1, fn m =>
            let
              val nIdx = m + k
              val cn = Vector.sub (p, nIdx)
              val bk = Array.sub (Array.sub (binom, nIdx), k)
            in
              #mul r (cn, bk)
            end)))
    end

  (* Truncated series arithmetic in F[[T]] / (T^prec) *)
  fun fSerAdd (fld : 'a F.field, a : 'a F.elt vector, b : 'a F.elt vector) : 'a F.elt vector =
    Vector.tabulate (Vector.length a, fn i => F.add (fld, Vector.sub (a, i), Vector.sub (b, i)))

  fun fSerSub (fld : 'a F.field, a : 'a F.elt vector, b : 'a F.elt vector) : 'a F.elt vector =
    Vector.tabulate (Vector.length a, fn i => F.sub (fld, Vector.sub (a, i), Vector.sub (b, i)))

  fun fSerMul (fld : 'a F.field, a : 'a F.elt vector, b : 'a F.elt vector) : 'a F.elt vector =
    let
      val prec = Vector.length a
    in
      Vector.tabulate (prec, fn k =>
        let
          fun sumI (i, acc) =
            if i > k then acc
            else
              let
                val ai = Vector.sub (a, i)
                val bki = Vector.sub (b, k - i)
              in
                if F.isZero (fld, ai) orelse F.isZero (fld, bki) then sumI (i + 1, acc)
                else sumI (i + 1, F.add (fld, acc, F.mul (fld, ai, bki)))
              end
        in
          sumI (0, F.zero fld)
        end)
    end

  fun fSerInv (fld : 'a F.field, a : 'a F.elt vector) : 'a F.elt vector =
    let
      val prec = Vector.length a
      val inv0 = F.inv (fld, Vector.sub (a, 0))
      val arr = Array.array (prec, F.zero fld)
      val () = Array.update (arr, 0, inv0)
      fun fill k =
        if k >= prec then ()
        else
          let
            fun sumI (i, acc) =
              if i > k then acc
              else
                let val ai = Vector.sub (a, i) in
                  if F.isZero (fld, ai) then sumI (i + 1, acc)
                  else sumI (i + 1, F.add (fld, acc, F.mul (fld, ai, Array.sub (arr, k - i))))
                end
            val s = sumI (1, F.zero fld)
          in
            Array.update (arr, k, F.neg (fld, F.mul (fld, inv0, s)));
            fill (k + 1)
          end
      val () = fill 1
    in
      Array.vector arr
    end

  fun rfracTaylorInF (fld : 'a F.field, rf : 'a RatFunc.rfrac, prec : int) : 'a F.elt vector =
    if C.rfracIsZero rf then Vector.tabulate (prec, fn _ => F.zero fld)
    else
      let
        val bCtx = F.baseCtx fld
        val numShift = Vector.map (fn p => F.fromBasePoly (fld, p)) (polyTaylorShift (bCtx, RatFunc.numerator rf, prec))
        val den = RatFunc.denominator rf
      in
        if PolyCtx.degree den <= 0 then numShift
        else
          let
            val denShift = Vector.map (fn p => F.fromBasePoly (fld, p)) (polyTaylorShift (bCtx, den, prec))
          in
            fSerMul (fld, numShift, fSerInv (fld, denShift))
          end
      end

  (* Lift y(x + T) in F[[T]] / (T^prec) satisfying defPoly(x + T, Y(T)) = 0 with Y(0) = y *)
  fun liftYTaylor (fld : 'a F.field, prec : int) : 'a F.elt vector =
    let
      val n = F.degree fld
      val defP = F.definingPoly fld
      val coeffsT = Vector.tabulate (n + 1, fn i => rfracTaylorInF (fld, Vector.sub (defP, i), prec))
      val ktCtx = F.baseRatFuncCtx fld
      val ktR = #ring ktCtx
      val fyPoly = PolyCtx.deriv ktR defP
      val fyElt = F.fromCoeffs (fld, C.algToVec (ktCtx, n, C.algPolyRed ktCtx (defP, fyPoly)))
      val invFy0 = F.inv (fld, fyElt)
      (* Evaluate P(x + T, Y) in F[[T]] / (T^curPrec) *)
      fun evalDef (ySer : 'a F.elt vector) : 'a F.elt vector =
        let
          val m = Vector.length ySer
          fun slice s = Vector.tabulate (m, fn k => Vector.sub (s, k))
          fun horner (i, acc) =
            if i < 0 then acc
            else horner (i - 1, fSerAdd (fld, fSerMul (fld, acc, ySer), slice (Vector.sub (coeffsT, i))))
        in
          horner (n - 1, slice (Vector.sub (coeffsT, n)))
        end
      (* Lift one precision step at a time (or doubling) using fixed invFy0:
         since P(x+T, Y_k + d_k T^k) = P(x+T, Y_k) + f_y(x, y) d_k T^k (mod T^(k+1)),
         d_k = -([T^k] P(x+T, Y_k)) / f_y(x, y). *)
      val arr = Array.array (prec, F.zero fld)
      val () = Array.update (arr, 0, F.gen fld)
      fun liftStep k =
        if k >= prec then ()
        else
          let
            val curY = Vector.tabulate (k + 1, fn i => Array.sub (arr, i))
            val res = evalDef curY
            val rk = Vector.sub (res, k)
          in
            Array.update (arr, k, F.neg (fld, F.mul (fld, rk, invFy0)));
            liftStep (k + 1)
          end
      val () = liftStep 1
    in
      Array.vector arr
    end

  fun hasseSchmidtTable (fld : 'a F.field, elts : 'a F.elt vector, prec : int) : 'a F.elt MatCtx.mat =
    let
      val n = F.degree fld
      val ySer = liftYTaylor (fld, prec)
      (* Precompute powers 1, Y(T), ..., Y(T)^(n-1) in F[[T]] / (T^prec) *)
      val oneSer = Vector.tabulate (prec, fn k => if k = 0 then F.one fld else F.zero fld)
      val yPows =
        let
          fun build (i, cur, acc) =
            if i >= n then Vector.fromList (List.rev acc)
            else build (i + 1, fSerMul (fld, cur, ySer), cur :: acc)
        in
          build (0, oneSer, [])
        end
      fun expandElt (a : 'a F.elt) : 'a F.elt vector =
        let
          val cs = F.toCoeffs (fld, a)
          fun sumI (i, acc) =
            if i >= n then acc
            else
              let val ci = Vector.sub (cs, i) in
                if C.rfracIsZero ci then sumI (i + 1, acc)
                else
                  let val ciSer = rfracTaylorInF (fld, ci, prec) in
                    sumI (i + 1, fSerAdd (fld, acc, fSerMul (fld, ciSer, Vector.sub (yPows, i))))
                  end
              end
        in
          sumI (0, Vector.tabulate (prec, fn _ => F.zero fld))
        end
    in
      Vector.map expandElt elts
    end

  fun weierstrassPlaces (fld : 'a F.field) : ('a P.place * int) list =
    let
      val () = requireSeparable ("RiemannRoch.weierstrassPlaces", fld)
      val g = F.genus fld
    in
      if g < 2 then []
      else
        let
          val bdg = F.budget fld
          val fCtx = F.fieldCtx fld
          val holCoeffs = holomorphicBasisOverExactConst fld
          (* Find lexicographically minimal Schmidt order sequence eps_0 < ... < eps_{g-1}
             such that det(D_x^(eps_j)(f_i)) <> 0. Increase prec until rank = g. *)
          val maxPrec = Int.min (#maxSeriesPrec bdg, Int.max (4 * g, 64))
          fun findWronskian (prec : int) =
            let
              val tab = hasseSchmidtTable (fld, holCoeffs, prec)
              (* Echelonize over F: pivot columns are the exact minimal order sequence! *)
              val {pivots, rank, ...} = MatCtx.echelonForm fCtx tab
            in
              if rank = g then
                let
                  val epsSum = Vector.foldl (op +) 0 pivots
                  val wMat = Vector.tabulate (g, fn i =>
                    let val row = Vector.sub (tab, i) in
                      Vector.tabulate (g, fn j => Vector.sub (row, Vector.sub (pivots, j)))
                    end)
                  val wDet = MatCtx.det fCtx wMat
                in
                  (wDet, epsSum)
                end
              else if prec >= maxPrec then
                MathError.raiseError (MathError.Budget, "RiemannRoch.weierstrassPlaces",
                  "Hasse-Schmidt Wronskian order sequence exceeded series precision budget")
              else
                findWronskian (Int.min (maxPrec, prec * 2))
            end
          val (wDet, epsSum) = findWronskian (Int.max (2 * g, 4))
          val kDiv = D.canonicalDivisor fld
          val wDiv = D.add (D.principalDivisor (fld, wDet), D.scale (g + epsSum, kDiv))
        in
          D.toList wDiv
        end
    end

  (* ---- Divisor reduction and principal divisor tests ---- *)

  fun floorDiv (a : int, b : int) : int =
    let
      val q = a div b
      val r = a mod b
    in
      if r < 0 then q - 1 else q
    end

  fun firstBasisElement (degs : int vector, redBasis : 'a F.elt vector) : 'a F.elt option =
    let
      val n = Vector.length degs
      fun find i =
        if i >= n then NONE
        else if Vector.sub (degs, i) <= 0 then SOME (Vector.sub (redBasis, i))
        else find (i + 1)
    in
      find 0
    end

  fun reduction (d : 'a D.divisor, baseDiv : 'a D.divisor)
        : {reduced : 'a D.divisor, shift : int, witness : 'a F.elt} =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.reduction", fld)
      val degA = D.degree baseDiv
    in
      if degA <= 0 then
        MathError.raiseError (MathError.Domain, "RiemannRoch.reduction",
          "base divisor must have positive degree")
      else
        let
          val degD = D.degree d
          val rHi = floorDiv (degD, degA)
          (* Find largest r <= rHi with L(D - r * A) <> 0 *)
          fun findMaxR (rCur : int) =
            let
              val candDiv = D.sub (d, D.scale (rCur, baseDiv))
              val {degs, dim, redBasis} = hessReduce candDiv
            in
              if dim > 0 then
                case firstBasisElement (degs, redBasis) of
                  SOME w => (rCur, w)
                | NONE => findMaxR (rCur - 1)
              else
                findMaxR (rCur - 1)
            end
          val (rShift, witness) = findMaxR rHi
          val reducedDiv = D.add (D.sub (d, D.scale (rShift, baseDiv)), D.principalDivisor (fld, witness))
        in
          {reduced = reducedDiv, shift = rShift, witness = witness}
        end
    end

  fun isPrincipalDivisor (d : 'a D.divisor) : 'a F.elt option =
    let
      val fld = D.field d
      val () = requireSeparable ("RiemannRoch.isPrincipalDivisor", fld)
    in
      if D.degree d <> 0 then NONE
      else
        let
          val {degs, dim, redBasis} = hessReduce (D.neg d)
        in
          if dim = 0 then NONE
          else firstBasisElement (degs, redBasis)
        end
    end

  fun isLinearlyEquivalent (d1 : 'a D.divisor, d2 : 'a D.divisor) : 'a F.elt option =
    isPrincipalDivisor (D.sub (d1, d2))

  (* ---- Function field automorphisms Aut_K(F) ---- *)

  fun evalPolyAtElt (fld : 'a F.field, p : 'a PolyCtx.poly, u : 'a F.elt) : 'a F.elt =
    let
      val deg = PolyCtx.degree p
      fun go (k, acc) =
        if k < 0 then acc
        else go (k - 1, F.add (fld, F.mul (fld, acc, u), F.fromBase (fld, Vector.sub (p, k))))
    in
      if deg < 0 then F.zero fld else go (deg, F.zero fld)
    end

  fun evalRatFuncAtElt (fld : 'a F.field, rf : 'a RatFunc.rfrac, u : 'a F.elt) : 'a F.elt option =
    if C.rfracIsZero rf then SOME (F.zero fld)
    else
      let
        val denVal = evalPolyAtElt (fld, RatFunc.denominator rf, u)
      in
        if F.isZero (fld, denVal) then NONE
        else SOME (F.divF (fld, evalPolyAtElt (fld, RatFunc.numerator rf, u), denVal))
      end

  fun applyAutoPair (fld : 'a F.field, xImg : 'a F.elt, yImg : 'a F.elt, a : 'a F.elt) : 'a F.elt =
    let
      val cs = F.toCoeffs (fld, a)
      val n = F.degree fld
      fun horner (k, acc) =
        if k < 0 then acc
        else
          let
            val ckVal =
              case evalRatFuncAtElt (fld, Vector.sub (cs, k), xImg) of
                SOME v => v
              | NONE => MathError.raiseError (MathError.DivByZero, "RiemannRoch.field_auto.hom",
                  "automorphism denominator vanished")
          in
            horner (k - 1, F.add (fld, F.mul (fld, acc, yImg), ckVal))
          end
    in
      horner (n - 1, F.zero fld)
    end

  fun evalDefPolyAt (fld : 'a F.field, u : 'a F.elt, v : 'a F.elt) : 'a F.elt option =
    let
      val defP = F.definingPoly fld
      val n = F.degree fld
      fun horner (k, acc) =
        if k < 0 then SOME acc
        else
          case evalRatFuncAtElt (fld, Vector.sub (defP, k), u) of
            NONE => NONE
          | SOME ck => horner (k - 1, F.add (fld, F.mul (fld, acc, v), ck))
    in
      horner (n - 1, F.one fld)
    end

  (* Enumerate all elements of a finite field F_q *)
  fun enumFiniteField (ffCtx : 'a RingCtx.finite_field_ctx) : 'a vector =
    let
      val r = #ring (#field ffCtx)
      val p = #prime ffCtx
      val degExt = #degree ffCtx
      val q = #order ffCtx
      val gGen = #primRoot ffCtx
      val gBasis = Vector.tabulate (degExt, fn i => RingCtx.pow r (gGen, IntInf.fromInt i))
      fun decode (idx : IntInf.int) : 'a =
        let
          fun loop (i, rem, acc) =
            if i >= degExt orelse rem = zeroI then acc
            else
              let
                val (qNext, digit) = IntInf.quotRem (rem, p)
                val term = #mul r (#fromInt r digit, Vector.sub (gBasis, i))
              in
                loop (i + 1, qNext, #add r (acc, term))
              end
        in
          loop (0, idx, #zero r)
        end
    in
      Vector.tabulate (IntInf.toInt q, fn i => decode (IntInf.fromInt i))
    end

  (* Find all roots v in F of f(u, v) = 0 for a non-constant u in F *)
  fun findYImages (fld : 'a F.field, u : 'a F.elt, goodPlaces : 'a P.place list) : 'a F.elt list =
    let
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val n = F.degree fld
      val defP = F.definingPoly fld
      (* Evaluate coefficients c_i(u) in F; if any denominator vanishes, u is invalid *)
      fun collectCoeffs (i, acc) =
        if i >= n then SOME (Vector.fromList (List.rev acc))
        else
          case evalRatFuncAtElt (fld, Vector.sub (defP, i), u) of
            NONE => NONE
          | SOME ci => collectCoeffs (i + 1, ci :: acc)
    in
      case collectCoeffs (0, []) of
        NONE => []
      | SOME cVec =>
          if n = 1 then
            [F.neg (fld, Vector.sub (cVec, 0))]
          else if n = 2 andalso #characteristic r <> IntInf.fromInt 2 then
            (* Exact quadratic square-root test via isPrincipalDivisor (works over Q and F_q!) *)
            let
              val c0 = Vector.sub (cVec, 0)
              val c1 = Vector.sub (cVec, 1)
              val twoF = F.fromBase (fld, #fromInt r (IntInf.fromInt 2))
              val fourF = F.fromBase (fld, #fromInt r (IntInf.fromInt 4))
              val disc = F.sub (fld, F.mul (fld, c1, c1), F.mul (fld, fourF, c0))
            in
              if F.isZero (fld, disc) then
                [F.divF (fld, F.neg (fld, c1), twoF)]
              else
                let
                  val dDisc = D.principalDivisor (fld, disc)
                  val allEven = List.all (fn (_, e) => e mod 2 = 0) (D.toList dDisc)
                in
                  if not allEven then []
                  else
                    let
                      val halfDiv = D.fromList (fld, List.map (fn (pl, e) => (pl, e div 2)) (D.toList dDisc))
                    in
                      case isPrincipalDivisor halfDiv of
                        NONE => []
                      | SOME z0 =>
                          let
                            val ratio = F.divF (fld, disc, F.mul (fld, z0, z0))
                            (* ratio is a nonzero constant in K_tilde! Check if square in K (when cDeg = 1) *)
                            val csRat = F.toCoeffs (fld, ratio)
                            val isConstBase =
                              let
                                val rf0 = Vector.sub (csRat, 0)
                                fun restZero i =
                                  if i >= n then true
                                  else C.rfracIsZero (Vector.sub (csRat, i)) andalso restZero (i + 1)
                              in
                                PolyCtx.degree (RatFunc.numerator rf0) <= 0 andalso
                                PolyCtx.degree (RatFunc.denominator rf0) <= 0 andalso restZero 1
                              end
                            fun sqrtInBase (s : 'a) : 'a option =
                              case F.finiteFieldOpt fld of
                                SOME ffCtx =>
                                  let
                                    val sqPoly = PolyCtx.normalize r (Vector.fromList [#neg r s, #zero r, #one r])
                                  in
                                    case PolyCtx.rootsFiniteField ffCtx sqPoly of
                                      (rt, _) :: _ => SOME rt
                                    | [] => NONE
                                  end
                              | NONE =>
                                  (* Try base factorizer on t^2 - s *)
                                  let
                                    val sqPoly = PolyCtx.normalize r (Vector.fromList [#neg r s, #zero r, #one r])
                                    val (_, facs) = F.factorBasePoly (fld, sqPoly)
                                  in
                                    case List.find (fn (g, _) => PolyCtx.degree g = 1) facs of
                                      SOME (lin, _) => SOME (#neg r (Vector.sub (lin, 0)))
                                    | NONE => NONE
                                  end
                          in
                            if not isConstBase then []
                            else
                              let val cScalar = Vector.sub (RatFunc.numerator (Vector.sub (csRat, 0)), 0) in
                                case sqrtInBase cScalar of
                                  NONE => []
                                | SOME rt =>
                                    let
                                      val sElt = F.mul (fld, F.fromBase (fld, rt), z0)
                                      val v1 = F.divF (fld, F.sub (fld, sElt, c1), twoF)
                                      val v2 = F.divF (fld, F.sub (fld, F.neg (fld, sElt), c1), twoF)
                                    in
                                      if F.equal (fld, v1, v2) then [v1] else [v1, v2]
                                    end
                              end
                          end
                    end
                end
            end
          else
            (* General degree n (including char 2 and n >= 3):
               Bound poles of v by B_u = sum max_{i < n} floor(max(0, -v_Q(c_i(u))) / (n - i)) * Q,
               then lift simple roots at a good place P0 via Hensel and solve linear system in L(B_u)! *)
            let
              val polePlaces =
                let
                  fun addP (pl, acc) =
                    if List.exists (fn q => P.equal (pl, q)) acc then acc else pl :: acc
                  fun scan (i, acc) =
                    if i >= n then acc
                    else
                      let val ci = Vector.sub (cVec, i) in
                        if F.isZero (fld, ci) then scan (i + 1, acc)
                        else scan (i + 1, List.foldl (fn ((pl, _), a) => addP (pl, a)) acc (P.poles (fld, ci)))
                      end
                in
                  scan (0, [])
                end
              val boundTerms =
                List.mapPartial (fn pl =>
                  let
                    fun maxPole (i, cur) =
                      if i >= n then cur
                      else
                        let val ci = Vector.sub (cVec, i) in
                          if F.isZero (fld, ci) then maxPole (i + 1, cur)
                          else
                            let
                              val vp = P.valuation (pl, ci)
                              val need = if vp < 0 then (~vp) div (n - i) else 0
                            in
                              maxPole (i + 1, Int.max (cur, need))
                            end
                        end
                    val mp = maxPole (0, 0)
                  in
                    if mp > 0 then SOME (pl, mp) else NONE
                  end) polePlaces
              val boundDiv = D.fromList (fld, boundTerms)
              val rrB = riemannRochSpace boundDiv
              val dimB = #dim rrB
              val basisB = #basis rrB
              (* Pick a good place P0 not in polePlaces where f(u(P0), Y) is separable *)
              fun tryPlace [] = []
                | tryPlace (p0 :: rest) =
                    if List.exists (fn q => P.equal (p0, q)) polePlaces then tryPlace rest
                    else
                      let
                        val resCtx = P.residueFieldCtx p0
                        val resR = #ring resCtx
                        val cMod = Vector.tabulate (n + 1, fn i =>
                          if i = n then #one resR
                          else P.evaluate (p0, Vector.sub (cVec, i)))
                        val gPoly = PolyCtx.normalize resR cMod
                        val dgPoly = PolyCtx.deriv resR gPoly
                        val gGcd = PolyCtx.gcd resCtx (gPoly, dgPoly)
                      in
                        if PolyCtx.degree gGcd > 0 then tryPlace rest
                        else
                          (* Find all roots of gPoly in kappa(P0) *)
                          let
                            val rootsInRes : 'a P.res_elt list =
                              case F.finiteFieldOpt fld of
                                SOME ffCtx =>
                                  let
                                    (* Enumerate kappa(P0) if small, or use base poly factoring when deg(P0) = 1 *)
                                    val mRes = P.residueDegree p0
                                  in
                                    if mRes = 1 then
                                      let
                                        val gBase = PolyCtx.normalize r (Vector.map (fn re =>
                                          case P.residueToBaseOpt (p0, re) of
                                            SOME s => s
                                          | NONE => #zero r) gPoly)
                                      in
                                        List.map (fn (rt, _) => P.residueFromBase (p0, rt))
                                          (PolyCtx.rootsFiniteField ffCtx gBase)
                                      end
                                    else
                                      let
                                        val baseElems = enumFiniteField ffCtx
                                        val qInt = Vector.length baseElems
                                        val total = IntInf.toInt (C.intInfPow (IntInf.fromInt qInt, mRes))
                                        fun scan (code, acc) =
                                          if code >= total then acc
                                          else
                                            let
                                              fun build (i, rem, cs) =
                                                if i >= mRes then Vector.fromList (List.rev cs)
                                                else build (i + 1, rem div qInt, Vector.sub (baseElems, rem mod qInt) :: cs)
                                              val cand = P.residueFromCoords (p0, build (0, code, []))
                                            in
                                              if #isZero resR (PolyCtx.eval resR (gPoly, cand)) then
                                                scan (code + 1, cand :: acc)
                                              else scan (code + 1, acc)
                                            end
                                      in
                                        scan (0, [])
                                      end
                                  end
                              | NONE =>
                                  if P.residueDegree p0 = 1 then
                                    let
                                      val gBase = PolyCtx.normalize r (Vector.map (fn re =>
                                        case P.residueToBaseOpt (p0, re) of
                                          SOME s => s
                                        | NONE => #zero r) gPoly)
                                      val (_, facs) = F.factorBasePoly (fld, gBase)
                                    in
                                      List.mapPartial (fn (h, _) =>
                                        if PolyCtx.degree h = 1 then
                                          SOME (P.residueFromBase (p0, #neg r (Vector.sub (h, 0))))
                                        else NONE) facs
                                    end
                                  else []
                          in
                            if List.null rootsInRes then []
                            else
                              let
                                val prec = dimB + 2
                                val cSers = Vector.tabulate (n + 1, fn i =>
                                  if i = n then PowerSeries.fromPoly resR (Vector.fromList [#one resR], prec)
                                  else P.expandAtPlace (p0, Vector.sub (cVec, i), prec))
                                (* Precompute local expansions of basisB at p0 as K-rows *)
                                val mRes = P.residueDegree p0
                                val basisSers = Vector.map (fn b => P.expandAtPlace (p0, b, prec)) basisB
                                val lhsMat =
                                  Vector.tabulate (dimB, fn i =>
                                    let val s = Vector.sub (basisSers, i) in
                                      Vector.tabulate (prec * mRes, fn idx =>
                                        let
                                          val k = idx div mRes
                                          val j = idx mod mRes
                                          val ck = PowerSeries.coeff resR (s, k)
                                        in
                                          Vector.sub (P.residueToCoords (p0, ck), j)
                                        end)
                                    end)
                                fun liftRoot (r0 : 'a P.res_elt) : 'a F.elt option =
                                  let
                                    val dg0 = PolyCtx.eval resR (dgPoly, r0)
                                    val invDg0 = #inv resCtx dg0
                                    val arr = Array.array (prec, #zero resR)
                                    val () = Array.update (arr, 0, r0)
                                    fun evalAt (ySer : 'a P.res_elt PowerSeries.ser) =
                                      let
                                        fun horner (i, acc) =
                                          if i < 0 then acc
                                          else horner (i - 1, PowerSeries.add resR
                                            (PowerSeries.mul resR (acc, ySer), Vector.sub (cSers, i)))
                                      in
                                        horner (n - 1, Vector.sub (cSers, n))
                                      end
                                    fun step k =
                                      if k >= prec then ()
                                      else
                                        let
                                          val curSer = PowerSeries.fromCoeffs resR
                                            {valuation = 0, coeffs = Vector.tabulate (k + 1, fn i => Array.sub (arr, i))}
                                          val ev = evalAt curSer
                                          val rk = PowerSeries.coeff resR (ev, k)
                                        in
                                          Array.update (arr, k, #neg resR (#mul resR (rk, invDg0)));
                                          step (k + 1)
                                        end
                                    val () = step 1
                                    val rhs = Vector.tabulate (prec * mRes, fn idx =>
                                      let
                                        val k = idx div mRes
                                        val j = idx mod mRes
                                      in
                                        Vector.sub (P.residueToCoords (p0, Array.sub (arr, k)), j)
                                      end)
                                  in
                                    case MatCtx.inverseImage bCtx (lhsMat, Vector.fromList [rhs]) of
                                      NONE => NONE
                                    | SOME sol =>
                                        let
                                          val vCand = MathMap.applyHom (#map rrB, Vector.sub (sol, 0))
                                        in
                                          case evalDefPolyAt (fld, u, vCand) of
                                            SOME z => if F.isZero (fld, z) then SOME vCand else NONE
                                          | NONE => NONE
                                        end
                                  end
                              in
                                List.mapPartial liftRoot rootsInRes
                              end
                          end
                      end
            in
              if dimB = 0 then [] else tryPlace goodPlaces
            end
    end

  fun buildAutoRecords (fld : 'a F.field, pairs : ('a F.elt * 'a F.elt) list) : 'a field_auto list =
    let
      val fName = #name (#ring (F.fieldCtx fld))
      val xElt = F.baseGen fld
      val yElt = F.gen fld
      fun findInverse (xImg, yImg) =
        List.find (fn (x2, y2) =>
          F.equal (fld, applyAutoPair (fld, x2, y2, xImg), xElt) andalso
          F.equal (fld, applyAutoPair (fld, x2, y2, yImg), yElt)) pairs
    in
      List.map (fn (xImg, yImg) =>
        let
          val invOpt = findInverse (xImg, yImg)
          val preOpt =
            case invOpt of
              SOME (xi, yi) => SOME (fn b => SOME (applyAutoPair (fld, xi, yi, b)))
            | NONE => NONE
          val mp = MathMap.totalMap {
            domainName = fName,
            codomainName = fName,
            apply = fn a => applyAutoPair (fld, xImg, yImg, a),
            preimageOpt = preOpt
          }
          val hm = MathMap.makeHom {
            kind = MathMap.FieldHom,
            map = mp,
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME true,
            kernelGensOpt = SOME [],
            imageGensOpt = NONE
          }
        in
          {field = fld, xImage = xImg, yImage = yImg, hom = hm}
        end) pairs
    end

  fun dedupPairs (fld : 'a F.field, pairs : ('a F.elt * 'a F.elt) list) : ('a F.elt * 'a F.elt) list =
    let
      fun addP (p as (x1, y1), acc) =
        if List.exists (fn (x2, y2) => F.equal (fld, x1, x2) andalso F.equal (fld, y1, y2)) acc then acc
        else p :: acc
    in
      List.rev (List.foldl addP [] pairs)
    end

  fun automorphisms (fld : 'a F.field) : 'a field_auto list =
    let
      val () = requireSeparable ("RiemannRoch.automorphisms", fld)
      val bdg = F.budget fld
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val g = F.genus fld
      val n = F.degree fld
      val xElt = F.baseGen fld
      val yElt = F.gen fld
    in
      case F.finiteFieldOpt fld of
        NONE =>
          if g <= 1 then
            MathError.raiseError (MathError.Unsupported, "RiemannRoch.automorphisms",
              "automorphism group of genus <= 1 function field over infinite constant field may be infinite")
          else
            (* Genus >= 2 over infinite field (e.g. Q): check hyperelliptic / low-degree Weierstrass symmetries *)
            let
              val wPlaces = weierstrassPlaces fld
              val deg1W = List.mapPartial (fn (pl, _) => if P.degree pl = 1 then SOME pl else NONE) wPlaces
              val goodPlaces =
                let
                  fun collect (k, acc) =
                    if k > 10 then acc
                    else collect (k + 1, acc @ P.placesAboveLinear (fld, #fromInt r (IntInf.fromInt k)))
                in
                  collect (0, [])
                end
              (* Always include identity and test x |-> x (finds hyperelliptic involution y |-> -y etc.) *)
              val fixXPairs = List.map (fn v => (xElt, v)) (findYImages (fld, xElt, goodPlaces))
              (* For degree-2 hyperelliptic curves with >= 3 rational Weierstrass places,
                 enumerate Mobius maps permuting rational branch values in P^1(K). *)
              val extraPairs =
                if n <> 2 then []
                else
                  let
                    datatype pt1 = Fin of 'a | Inf
                    fun ptOfPlace pl =
                      if P.isInfinite pl then Inf
                      else
                        case P.evaluateOpt (pl, xElt) of
                          SOME re =>
                            (case P.residueToBaseOpt (pl, re) of
                               SOME c => Fin c
                             | NONE => Inf)
                        | NONE => Inf
                    fun ptEq (Inf, Inf) = true
                      | ptEq (Fin a, Fin b) = #equal r (a, b)
                      | ptEq _ = false
                    fun dedupPts [] = []
                      | dedupPts (p :: ps) =
                          if List.exists (fn q => ptEq (p, q)) ps then dedupPts ps else p :: dedupPts ps
                    val pts = dedupPts (List.map ptOfPlace deg1W)
                    (* Given 3 distinct source points (p1, p2, p3) and 3 distinct target points (q1, q2, q3),
                       compute unique Mobius map u = (a*x + b)/(c*x + d) sending p_i |-> q_i. *)
                    fun crossMat (p1, p2, p3) =
                      (* Map (p1, p2, p3) -> (0, 1, oo) *)
                      case (p1, p2, p3) of
                        (Fin x1, Fin x2, Fin x3) =>
                          let
                            val s = #sub r (x2, x3)
                            val t = #sub r (x2, x1)
                          in
                            (s, #neg r (#mul r (s, x1)), t, #neg r (#mul r (t, x3)))
                          end
                      | (Inf, Fin x2, Fin x3) =>
                          (#zero r, #sub r (x2, x3), #one r, #neg r x3)
                      | (Fin x1, Inf, Fin x3) =>
                          (#one r, #neg r x1, #one r, #neg r x3)
                      | (Fin x1, Fin x2, Inf) =>
                          (#one r, #neg r x1, #zero r, #sub r (x2, x1))
                      | _ => (#one r, #zero r, #zero r, #one r)
                    fun matMul ((a1, b1, c1, d1), (a2, b2, c2, d2)) =
                      (#add r (#mul r (a1, a2), #mul r (b1, c2)),
                       #add r (#mul r (a1, b2), #mul r (b1, d2)),
                       #add r (#mul r (c1, a2), #mul r (d1, c2)),
                       #add r (#mul r (c1, b2), #mul r (d1, d2)))
                    fun matInv (a, b, c, d) = (d, #neg r b, #neg r c, a)
                    fun applyMobius ((a, b, c, d), x) =
                      let
                        val num = F.add (fld, F.mul (fld, F.fromBase (fld, a), x), F.fromBase (fld, b))
                        val den = F.add (fld, F.mul (fld, F.fromBase (fld, c), x), F.fromBase (fld, d))
                      in
                        if F.isZero (fld, den) then NONE else SOME (F.divF (fld, num, den))
                      end
                  in
                    case pts of
                      p1 :: p2 :: p3 :: _ =>
                        let
                          val mSrc = crossMat (p1, p2, p3)
                          val triples =
                            List.concat (List.map (fn q1 =>
                              List.concat (List.map (fn q2 =>
                                if ptEq (q1, q2) then []
                                else List.mapPartial (fn q3 =>
                                  if ptEq (q3, q1) orelse ptEq (q3, q2) then NONE
                                  else SOME (q1, q2, q3)) pts) pts)) pts)
                        in
                          List.concat (List.map (fn (q1, q2, q3) =>
                            let val m = matMul (matInv (crossMat (q1, q2, q3)), mSrc) in
                              case applyMobius (m, xElt) of
                                NONE => []
                              | SOME u => List.map (fn v => (u, v)) (findYImages (fld, u, goodPlaces))
                            end) triples)
                        end
                    | _ => []
                  end
            in
              buildAutoRecords (fld, dedupPairs (fld, (xElt, yElt) :: (fixXPairs @ extraPairs)))
            end
      | SOME ffCtx =>
          if g = 0 andalso n = 1 then
            (* Enumerate PGL_2(F_q) *)
            let
              val q = #order ffCtx
              val pglSize = IntInf.* (q, IntInf.- (IntInf.* (q, q), oneI))
              val () =
                if IntInf.> (pglSize, IntInf.fromInt (#maxClassGroupIters bdg)) then
                  MathError.raiseError (MathError.Budget, "RiemannRoch.automorphisms",
                    "PGL_2(F_q) size exceeds automorphism budget")
                else ()
              val elems = enumFiniteField ffCtx
              val qInt = Vector.length elems
              val oneK = #one r
              val zeroK = #zero r
              (* Canonical PGL_2 representatives: (a, b, 0, 1) with a <> 0, or (a, b, 1, d) with a*d - b <> 0 *)
              val pairs1 =
                List.concat (List.tabulate (qInt, fn ia =>
                  let val a = Vector.sub (elems, ia) in
                    if #isZero r a then []
                    else List.tabulate (qInt, fn ib =>
                      let
                        val b = Vector.sub (elems, ib)
                        val u = F.add (fld, F.mul (fld, F.fromBase (fld, a), xElt), F.fromBase (fld, b))
                        val v = hd (findYImages (fld, u, []))
                      in
                        (u, v)
                      end)
                  end))
              val pairs2 =
                List.concat (List.tabulate (qInt, fn ia =>
                  let val a = Vector.sub (elems, ia) in
                    List.concat (List.tabulate (qInt, fn ib =>
                      let val b = Vector.sub (elems, ib) in
                        List.mapPartial (fn id =>
                          let
                            val d = Vector.sub (elems, id)
                            val det = #sub r (#mul r (a, d), b)
                          in
                            if #isZero r det then NONE
                            else
                              let
                                val num = F.add (fld, F.mul (fld, F.fromBase (fld, a), xElt), F.fromBase (fld, b))
                                val den = F.add (fld, xElt, F.fromBase (fld, d))
                                val u = F.divF (fld, num, den)
                                val v = hd (findYImages (fld, u, []))
                              in
                                SOME (u, v)
                              end
                          end) (List.tabulate (qInt, fn id => id))
                      end))
                  end))
              val _ = (oneK, zeroK)
            in
              buildAutoRecords (fld, dedupPairs (fld, pairs1 @ pairs2))
            end
          else
            (* Global function field with g >= 1 (or non-standard g = 0):
               Map pole divisor D_x = div_oo(x) to candidate divisors D_x' preserving
               place degrees and gap sequences (restricted to Weierstrass places when applicable). *)
            let
              val dX = D.poleDivisor (fld, xElt)
              val dxTerms = D.toList dX
              val wPlaces = if g >= 2 then weierstrassPlaces fld else []
              val allW = List.map #1 wPlaces
              val goodPlaces =
                let
                  val p1 = P.placesOfDegree (fld, 1)
                in
                  if List.length p1 >= 4 then p1 else p1 @ P.placesOfDegree (fld, 2)
                end
              fun candTargetsFor (pl : 'a P.place) : 'a P.place list =
                let
                  val dPl = P.degree pl
                  val gapsPl = gapNumbers pl
                  val inW = g >= 2 andalso List.exists (fn q => P.equal (pl, q)) allW
                  val pool =
                    if inW then List.filter (fn q => P.degree q = dPl) allW
                    else P.placesOfDegree (fld, dPl)
                in
                  if g < 2 then pool
                  else List.filter (fn q => gapNumbers q = gapsPl) pool
                end
              (* Enumerate injective assignments of dxTerms to candidate places *)
              fun enumAssignments ([], chosenRev) = [List.rev chosenRev]
                | enumAssignments ((pl, mult) :: rest, chosenRev) =
                    let val cands = candTargetsFor pl in
                      List.concat (List.map (fn q =>
                        if List.exists (fn (q0, _) => P.equal (q, q0)) chosenRev then []
                        else enumAssignments (rest, (q, mult) :: chosenRev)) cands)
                    end
              val assignments = enumAssignments (dxTerms, [])
              val elems = enumFiniteField ffCtx
              val qInt = Vector.length elems
              val cDeg = F.exactConstantDegree fld
              val maxAutos = #maxClassGroupIters bdg
              fun enumForAssign (assign : ('a P.place * int) list, accPairs) =
                let
                  val dX' = D.fromList (fld, assign)
                  val rr = riemannRochSpace dX'
                  val dim = #dim rr
                  val basisVec = #basis rr
                  (* Skip constant-only subspace: count non-constant candidates up to budget *)
                  val totalCands = C.intInfPow (IntInf.fromInt qInt, dim)
                  val () =
                    if IntInf.> (totalCands, IntInf.fromInt maxAutos) then
                      MathError.raiseError (MathError.Budget, "RiemannRoch.automorphisms",
                        "candidate space L(sigma(div_oo(x))) exceeds automorphism search budget")
                    else ()
                  val totalInt = IntInf.toInt totalCands
                  (* Check u has exact pole divisor dX' (equivalently v_Q(u) = -mult at all (Q, mult) in assign) *)
                  fun hasExactPoles (u : 'a F.elt) : bool =
                    not (F.isZero (fld, u)) andalso
                    List.all (fn (q, mult) => P.valuation (q, u) = ~mult) assign
                  fun scan (code, acc) =
                    if code >= totalInt then acc
                    else
                      let
                        fun buildCoords (i, rem, cs) =
                          if i >= dim then Vector.fromList (List.rev cs)
                          else buildCoords (i + 1, rem div qInt, Vector.sub (elems, rem mod qInt) :: cs)
                        val u = MathMap.applyHom (#map rr, buildCoords (0, code, []))
                      in
                        if not (hasExactPoles u) then scan (code + 1, acc)
                        else
                          let
                            val ys = findYImages (fld, u, goodPlaces)
                            val newPairs = List.map (fn v => (u, v)) ys
                          in
                            scan (code + 1, newPairs @ acc)
                          end
                      end
                  val _ = cDeg
                in
                  scan (0, accPairs)
                end
              val allPairs = List.foldl enumForAssign [] assignments
            in
              buildAutoRecords (fld, dedupPairs (fld, allPairs))
            end
    end
end
