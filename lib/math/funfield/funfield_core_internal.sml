(* Internal mathematical engine shared by `AlgFunField`, `FunOrder`, `Places`,
   and `Divisor`: finite-field extension contexts, Trager characteristic-0
   extension factoring, Round-2 maximal orders over `K[t]`, prime ideal
   decomposition via Frobenius/Berlekamp and primitive-element splitting,
   Popov-Hess lattice reduction at infinity, and exact constant field / genus
   invariants. Not exported from `lib/math/funfield`. *)

structure FunFieldCoreInternal =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Basic polynomial and rational-function helpers over K[t] / K(t) ---- *)

  fun emptyPoly () : 'a PolyCtx.poly = Vector.fromList []

  fun onePoly (fctx : 'a RingCtx.field_ctx) : 'a PolyCtx.poly =
    Vector.fromList [#one (#ring fctx)]

  fun xPoly (fctx : 'a RingCtx.field_ctx) : 'a PolyCtx.poly =
    Vector.fromList [#zero (#ring fctx), #one (#ring fctx)]

  fun constPoly (fctx : 'a RingCtx.field_ctx) (c : 'a) : 'a PolyCtx.poly =
    if #isZero (#ring fctx) c then emptyPoly () else Vector.fromList [c]

  fun polyIsZero (p : 'a PolyCtx.poly) : bool = Vector.length p = 0

  fun polyScale (r : 'a RingCtx.ring_ctx) (c : 'a, p : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    if #isZero r c orelse polyIsZero p then emptyPoly ()
    else if #equal r (c, #one r) then p
    else PolyCtx.normalize r (Vector.map (fn ci => #mul r (c, ci)) p)

  fun polyLead (r : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly) : 'a =
    let val n = Vector.length p in
      if n = 0 then #zero r else Vector.sub (p, n - 1)
    end

  fun polyEqual (r : 'a RingCtx.ring_ctx) (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) : bool =
    let val na = Vector.length a in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else #equal r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in go 0 end
    end

  fun polyCompare (r : 'a RingCtx.ring_ctx) (a : 'a PolyCtx.poly, b : 'a PolyCtx.poly) : order =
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
                case #compare r (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i - 1)
                | ord => ord
          in go (na - 1) end
      | ord => ord
    end

  fun polyPow (r : 'a RingCtx.ring_ctx) (p : 'a PolyCtx.poly, e : int) : 'a PolyCtx.poly =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then PolyCtx.mul r (acc, base) else acc in
            if k = 1 then acc' else go (PolyCtx.mul r (base, base), k div 2, acc')
          end
    in
      go (p, e, Vector.fromList [#one r])
    end

  fun polyExactDiv (fctx : 'a RingCtx.field_ctx) (oper : string, a : 'a PolyCtx.poly, b : 'a PolyCtx.poly)
        : 'a PolyCtx.poly =
    case PolyCtx.exactDiv fctx (a, b) of
      SOME q => q
    | NONE => MathError.raiseError (MathError.Domain, oper, "expected exact polynomial division")

  fun polySplitAt (fctx : 'a RingCtx.field_ctx) (poly : 'a PolyCtx.poly, p : 'a PolyCtx.poly)
        : int * 'a PolyCtx.poly =
    if polyIsZero poly then (0, poly)
    else
      let
        fun loop (cur, v) =
          let val (q, rem) = PolyCtx.divRem fctx (cur, p) in
            if polyIsZero rem then loop (q, v + 1) else (v, cur)
          end
      in
        loop (poly, 0)
      end

  fun polyValAt (fctx : 'a RingCtx.field_ctx) (poly : 'a PolyCtx.poly, p : 'a PolyCtx.poly) : int =
    #1 (polySplitAt fctx (poly, p))

  (* Compute u^degBound * a(1/u) as a polynomial in u. Requires deg(a) <= degBound. *)
  fun polyReverse (r : 'a RingCtx.ring_ctx) (a : 'a PolyCtx.poly, degBound : int) : 'a PolyCtx.poly =
    let
      val na = Vector.length a
    in
      if na = 0 then emptyPoly ()
      else
        PolyCtx.normalize r (Vector.tabulate (degBound + 1, fn i =>
          let val j = degBound - i in
            if j >= 0 andalso j < na then Vector.sub (a, j) else #zero r
          end))
    end

  (* Substitute x |-> 1/u in a rational function r(x) in K(x), producing r(1/u) in K(u). *)
  fun rfracInvertVar (fctx : 'a RingCtx.field_ctx) (rf : 'a RatFunc.rfrac) : 'a RatFunc.rfrac =
    let
      val r = #ring fctx
      val num = RatFunc.numerator rf
      val den = RatFunc.denominator rf
    in
      if polyIsZero num then rf
      else
        let
          val m = Int.max (PolyCtx.degree num, PolyCtx.degree den)
          val nRev = polyReverse r (num, m)
          val dRev = polyReverse r (den, m)
        in
          RatFunc.make fctx (nRev, dRev)
        end
    end

  fun rfracZero (fctx : 'a RingCtx.field_ctx) : 'a RatFunc.rfrac =
    RatFunc.make fctx (emptyPoly (), onePoly fctx)

  fun rfracOne (fctx : 'a RingCtx.field_ctx) : 'a RatFunc.rfrac =
    RatFunc.make fctx (onePoly fctx, onePoly fctx)

  fun rfracFromPoly (fctx : 'a RingCtx.field_ctx) (p : 'a PolyCtx.poly) : 'a RatFunc.rfrac =
    RatFunc.make fctx (p, onePoly fctx)

  fun rfracIsZero (rf : 'a RatFunc.rfrac) : bool =
    polyIsZero (RatFunc.numerator rf)

  fun rfracValAtInf (rf : 'a RatFunc.rfrac) : int =
    PolyCtx.degree (RatFunc.denominator rf) - PolyCtx.degree (RatFunc.numerator rf)

  fun polyLcmList (fctx : 'a RingCtx.field_ctx) (ps : 'a PolyCtx.poly list) : 'a PolyCtx.poly =
    List.foldl (fn (p, acc) =>
      if polyIsZero p orelse PolyCtx.degree p = 0 then acc
      else PolyCtx.lcm fctx (acc, p)) (onePoly fctx) ps

  fun polyGcdList (fctx : 'a RingCtx.field_ctx) (ps : 'a PolyCtx.poly list) : 'a PolyCtx.poly =
    List.foldl (fn (p, acc) =>
      if polyIsZero p then acc
      else if polyIsZero acc then PolyCtx.makeMonic fctx p
      else PolyCtx.gcd fctx (acc, p)) (emptyPoly ()) ps

  fun clearVecDenom (fctx : 'a RingCtx.field_ctx) (v : 'a RatFunc.rfrac vector)
        : 'a PolyCtx.poly * 'a PolyCtx.poly vector =
    let
      val r = #ring fctx
      val den = Vector.foldl (fn (rf, acc) =>
        if rfracIsZero rf then acc
        else
          let val d = RatFunc.denominator rf in
            if PolyCtx.degree d <= 0 then acc else PolyCtx.lcm fctx (acc, d)
          end) (onePoly fctx) v
      val scaled = Vector.map (fn rf =>
        if rfracIsZero rf then emptyPoly ()
        else
          let
            val q = polyExactDiv fctx ("FunFieldCoreInternal.clearVecDenom", den, RatFunc.denominator rf)
          in
            PolyCtx.mul r (RatFunc.numerator rf, q)
          end) v
    in
      (den, scaled)
    end

  fun clearMatDenom (fctx : 'a RingCtx.field_ctx) (m : 'a RatFunc.rfrac MatCtx.mat)
        : 'a PolyCtx.poly * 'a PolyCtx.poly MatCtx.mat =
    let
      val r = #ring fctx
      val den = Vector.foldl (fn (row, acc0) =>
        Vector.foldl (fn (rf, acc) =>
          if rfracIsZero rf then acc
          else
            let val d = RatFunc.denominator rf in
              if PolyCtx.degree d <= 0 then acc else PolyCtx.lcm fctx (acc, d)
            end) acc0 row) (onePoly fctx) m
      val scaled = Vector.map (fn row =>
        Vector.map (fn rf =>
          if rfracIsZero rf then emptyPoly ()
          else
            let
              val q = polyExactDiv fctx ("FunFieldCoreInternal.clearMatDenom", den, RatFunc.denominator rf)
            in
              PolyCtx.mul r (RatFunc.numerator rf, q)
            end) row) m
    in
      (den, scaled)
    end

  fun intInfPow (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  (* ---- Finite-field extension context L = F_q[t] / (m(t)) ---- *)

  fun finiteFieldExtCtx (ffCtx : 'a RingCtx.finite_field_ctx, modPoly0 : 'a PolyCtx.poly)
        : 'a PolyCtx.poly RingCtx.finite_field_ctx =
    let
      val fctx = #field ffCtx
      val r = #ring fctx
      val modPoly = PolyCtx.makeMonic fctx (PolyCtx.normalize r modPoly0)
      val d = PolyCtx.degree modPoly
    in
      if d < 1 then
        MathError.raiseError (MathError.Domain, "FunFieldCoreInternal.finiteFieldExtCtx",
          "extension modulus must have degree >= 1")
      else
        let
          val extField = PolyCtx.algExtFieldCtx fctx (modPoly, "a")
          val extR = #ring extField
          val p = #prime ffCtx
          val baseDeg = #degree ffCtx
          val qBase = #order ffCtx
          val totalDeg = baseDeg * d
          val totalOrder = intInfPow (qBase, d)
          fun frobExt (a : 'a PolyCtx.poly, k : int) : 'a PolyCtx.poly =
            let
              val km0 = k mod totalDeg
              val km = if km0 < 0 then km0 + totalDeg else km0
              val aRed = #2 (PolyCtx.divRem fctx (PolyCtx.normalize r a, modPoly))
            in
              if km = 0 orelse polyIsZero aRed then aRed
              else PolyCtx.powMod fctx (aRed, intInfPow (p, km), modPoly)
            end
          val primRootElem =
            if d = 1 then constPoly fctx (#primRoot ffCtx)
            else
              let
                val nm1 = IntInf.- (totalOrder, oneI)
                val {factors = primeFacs, ...} = FactorInt.factorInt nm1
                val checkExps = List.map (fn (pr, _) => IntInf.quot (nm1, pr)) primeFacs
                val oneE = #one extR
                val basePrim = #primRoot ffCtx
                val baseBasis = Vector.tabulate (baseDeg, fn i => RingCtx.pow r (basePrim, IntInf.fromInt i))
                fun decodeBaseElem (idx : IntInf.int) : 'a =
                  let
                    fun loop (i, rem, acc) =
                      if i >= baseDeg orelse rem = zeroI then acc
                      else
                        let
                          val (qNext, digit) = IntInf.quotRem (rem, p)
                          val term = #mul r (#fromInt r digit, Vector.sub (baseBasis, i))
                        in
                          loop (i + 1, qNext, #add r (acc, term))
                        end
                  in
                    loop (0, idx, #zero r)
                  end
                fun decodePoly (idx : IntInf.int) : 'a PolyCtx.poly =
                  let
                    fun loop (i, rem, acc) =
                      if i >= d then PolyCtx.normalize r (Vector.fromList (List.rev acc))
                      else
                        let val (qNext, digit) = IntInf.quotRem (rem, qBase) in
                          loop (i + 1, qNext, decodeBaseElem digit :: acc)
                        end
                  in
                    loop (0, idx, [])
                  end
                fun isPrim (g : 'a PolyCtx.poly) : bool =
                  not (#isZero extR g) andalso
                  List.all (fn ex => not (#equal extR (PolyCtx.powMod fctx (g, ex, modPoly), oneE))) checkExps
                fun search (idx : IntInf.int) : 'a PolyCtx.poly =
                  if IntInf.>= (idx, totalOrder) then
                    MathError.raiseError (MathError.NotIrreducible, "FunFieldCoreInternal.finiteFieldExtCtx",
                      "failed to find primitive root: modulus may be reducible")
                  else
                    let val cand = decodePoly idx in
                      if isPrim cand then cand else search (IntInf.+ (idx, oneI))
                    end
              in
                search qBase
              end
        in
          {field = extField,
           prime = p,
           degree = totalDeg,
           order = totalOrder,
           primRoot = primRootElem,
           frobenius = frobExt}
        end
    end

  (* ---- Trager characteristic-0 factoring over L = K[t]/(m(t)) ---- *)

  fun tragerFactorExt
        (baseCtx : 'a RingCtx.field_ctx,
         factorUni : 'a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list,
         modPoly0 : 'a PolyCtx.poly,
         g0 : 'a PolyCtx.poly PolyCtx.poly)
        : 'a PolyCtx.poly * ('a PolyCtx.poly PolyCtx.poly * int) list =
    let
      val r = #ring baseCtx
      val modPoly = PolyCtx.makeMonic baseCtx (PolyCtx.normalize r modPoly0)
      val dMod = PolyCtx.degree modPoly
    in
      if dMod < 1 then
        MathError.raiseError (MathError.Domain, "FunFieldCoreInternal.tragerFactorExt",
          "extension modulus must have degree >= 1")
      else
        let
          val extCtx = PolyCtx.algExtFieldCtx baseCtx (modPoly, "a")
          val extR = #ring extCtx
          val g = PolyCtx.normalize extR g0
        in
          if Vector.length g = 0 then
            MathError.raiseError (MathError.Domain, "FunFieldCoreInternal.tragerFactorExt",
              "cannot factor zero polynomial")
          else
            let
              val lc = polyLead extR g
            in
              if PolyCtx.degree g = 0 then (lc, [])
              else if dMod = 1 then
                (* L = K via t |-> -m_0 *)
                let
                  val gBase = PolyCtx.normalize r (Vector.map (fn ci =>
                    if polyIsZero ci then #zero r else Vector.sub (ci, 0)) g)
                  val (_, facs) = factorUni gBase
                  val lifted = List.map (fn (fBase, e) =>
                    (PolyCtx.normalize extR (Vector.map (constPoly baseCtx) fBase), e)) facs
                in
                  (lc, lifted)
                end
              else
                let
                  val sqf = PolyCtx.factorSqfField extCtx (PolyCtx.makeMonic extCtx g)
                  val spec2 : MPoly.ring_spec = {vars = Vector.fromList ["_t", "_y"]}
                  val mMp =
                    let
                      val terms =
                        Vector.foldli (fn (i, c, acc) =>
                          if #isZero r c then acc
                          else (c, Vector.fromList [i, 0]) :: acc) [] modPoly
                    in
                      MPoly.fromTerms r (spec2, terms)
                    end
                  fun shiftPoly (h : 'a PolyCtx.poly PolyCtx.poly, s : IntInf.int)
                        : 'a PolyCtx.poly PolyCtx.poly =
                    if s = zeroI then h
                    else
                      let
                        (* y |-> y - s * alpha where alpha = xPoly *)
                        val sAlpha = polyScale r (#fromInt r (IntInf.~ s), xPoly baseCtx)
                        val lin = PolyCtx.normalize extR (Vector.fromList [sAlpha, #one extR])
                      in
                        PolyCtx.compose extR (h, lin)
                      end
                  fun normPoly (h : 'a PolyCtx.poly PolyCtx.poly) : 'a PolyCtx.poly =
                    let
                      val terms =
                        Vector.foldli (fn (j, cj, acc0) =>
                          Vector.foldli (fn (i, cij, acc) =>
                            if #isZero r cij then acc
                            else (cij, Vector.fromList [i, j]) :: acc) acc0 cj) [] h
                      val hMp = MPoly.fromTerms r (spec2, terms)
                      val resMp = MPoly.resultantField baseCtx (mMp, hMp, 0)
                      val degY = MPoly.degreeIn (resMp, 1)
                    in
                      if degY < 0 then emptyPoly ()
                      else
                        let
                          val arr = Array.array (degY + 1, #zero r)
                          val () = List.app (fn (c, mono) =>
                            let val ky = Vector.sub (mono, 1) in
                              Array.update (arr, ky, #add r (Array.sub (arr, ky), c))
                            end) (MPoly.toTerms resMp)
                        in
                          PolyCtx.normalize r (Array.vector arr)
                        end
                    end
                  fun factorSqfPart (hMonic : 'a PolyCtx.poly PolyCtx.poly)
                        : 'a PolyCtx.poly PolyCtx.poly list =
                    if PolyCtx.degree hMonic <= 1 then [hMonic]
                    else
                      let
                        fun tryShift (s : int) : 'a PolyCtx.poly PolyCtx.poly list =
                          if s > 200 then
                            MathError.raiseError (MathError.Budget, "FunFieldCoreInternal.tragerFactorExt",
                              "exceeded Trager shift attempts")
                          else
                            let
                              val sInf = IntInf.fromInt s
                              val hs = shiftPoly (hMonic, sInf)
                              val nPoly = normPoly hs
                              val dnPoly = PolyCtx.deriv r nPoly
                              val gSqf = PolyCtx.gcd baseCtx (nPoly, dnPoly)
                            in
                              if PolyCtx.degree gSqf > 0 then tryShift (s + 1)
                              else
                                let
                                  val (_, nFacs) = factorUni nPoly
                                  fun extract ([], _, acc) = List.rev acc
                                    | extract ((ni, _) :: rest, curH, acc) =
                                        if PolyCtx.degree curH <= 0 then List.rev acc
                                        else
                                          let
                                            val niLifted = PolyCtx.normalize extR (Vector.map (constPoly baseCtx) ni)
                                            val gFactor = PolyCtx.gcd extCtx (curH, niLifted)
                                          in
                                            if PolyCtx.degree gFactor > 0 then
                                              let
                                                val (nextH, _) = PolyCtx.divRem extCtx (curH, gFactor)
                                                val unshifted = PolyCtx.makeMonic extCtx (shiftPoly (gFactor, IntInf.~ sInf))
                                              in
                                                extract (rest, nextH, unshifted :: acc)
                                              end
                                            else
                                              extract (rest, curH, acc)
                                          end
                                in
                                  extract (nFacs, hs, [])
                                end
                            end
                      in
                        tryShift 0
                      end
                  val allFacs =
                    List.concat (List.map (fn (h, e) =>
                      List.map (fn irred => (irred, e)) (factorSqfPart h)) sqf)
                in
                  (lc, allFacs)
                end
            end
        end
    end

  (* ---- Field arithmetic in K(t)[y]/(f(t, y)) where f is monic of degree n ---- *)

  fun algPolyRed (ktCtx : 'a RatFunc.rfrac RingCtx.field_ctx)
                 (defPoly : 'a RatFunc.rfrac PolyCtx.poly, a : 'a RatFunc.rfrac PolyCtx.poly)
        : 'a RatFunc.rfrac PolyCtx.poly =
    #2 (PolyCtx.divRem ktCtx (PolyCtx.normalize (#ring ktCtx) a, defPoly))

  fun algToVec (ktCtx : 'a RatFunc.rfrac RingCtx.field_ctx, n : int, p : 'a RatFunc.rfrac PolyCtx.poly)
        : 'a RatFunc.rfrac vector =
    let val len = Vector.length p val z = #zero (#ring ktCtx) in
      Vector.tabulate (n, fn i => if i < len then Vector.sub (p, i) else z)
    end

  fun algFromVec (ktCtx : 'a RatFunc.rfrac RingCtx.field_ctx, v : 'a RatFunc.rfrac vector)
        : 'a RatFunc.rfrac PolyCtx.poly =
    PolyCtx.normalize (#ring ktCtx) v

  fun algMulVec (ktCtx : 'a RatFunc.rfrac RingCtx.field_ctx,
                 defPoly : 'a RatFunc.rfrac PolyCtx.poly,
                 n : int,
                 a : 'a RatFunc.rfrac vector,
                 b : 'a RatFunc.rfrac vector) : 'a RatFunc.rfrac vector =
    let
      val ktR = #ring ktCtx
      val prod = PolyCtx.mul ktR (algFromVec (ktCtx, a), algFromVec (ktCtx, b))
    in
      algToVec (ktCtx, n, algPolyRed ktCtx (defPoly, prod))
    end

  fun vecMatMul (r : 'a RingCtx.ring_ctx) (v : 'a vector, m : 'a MatCtx.mat) : 'a vector =
    let
      val rows = Vector.length v
      val cols = if rows = 0 then 0 else Vector.length (Vector.sub (m, 0))
    in
      Vector.tabulate (cols, fn j =>
        let
          fun go (i, acc) =
            if i >= rows then acc
            else go (i + 1, #add r (acc, #mul r (Vector.sub (v, i), Vector.sub (Vector.sub (m, i), j))))
        in
          go (0, #zero r)
        end)
    end

  (* ---- Structure constants & trace Gram matrix of a K[t]-order ---- *)

  (* Given monic fInt in K[t][y] (lifted to K(t)[y] as defPoly) and basisMat (n x n over K(t)),
     computes:
     - basisMatInv (n x n over K(t))
     - multTable[i][j][k] in K[t] (exact polynomial coordinates of w_i * w_j in w_0, ..., w_{n-1})
     - traceGram[i][j] in K[t]
     - discPoly in K[t] *)
  fun computeOrderStructure
        (baseCtx : 'a RingCtx.field_ctx,
         defPoly : 'a RatFunc.rfrac PolyCtx.poly,
         basisMat : 'a RatFunc.rfrac MatCtx.mat)
        : {basisMatInv : 'a RatFunc.rfrac MatCtx.mat,
           multTable : 'a PolyCtx.poly vector vector vector,
           traceGram : 'a PolyCtx.poly MatCtx.mat,
           discPoly : 'a PolyCtx.poly} =
    let
      val r = #ring baseCtx
      val ktCtx = RatFunc.fieldCtx baseCtx
      val ktR = #ring ktCtx
      val n = Vector.length basisMat
      val basisMatInv =
        case MatCtx.invOpt ktCtx basisMat of
          SOME invM => invM
        | NONE => MathError.raiseError (MathError.Singular, "FunFieldCoreInternal.computeOrderStructure",
            "order basis matrix is singular")
      fun toExactPoly (oper : string, rf : 'a RatFunc.rfrac) : 'a PolyCtx.poly =
        if rfracIsZero rf then emptyPoly ()
        else
          let val d = RatFunc.denominator rf in
            if PolyCtx.degree d = 0 then
              polyScale r (#inv baseCtx (Vector.sub (d, 0)), RatFunc.numerator rf)
            else
              MathError.raiseError (MathError.Domain, oper,
                "order basis is not closed under multiplication over K[t]")
          end
      val multTable =
        Vector.tabulate (n, fn i =>
          let val wi = Vector.sub (basisMat, i) in
            Vector.tabulate (n, fn j =>
              let
                val wj = Vector.sub (basisMat, j)
                val prodPow = algMulVec (ktCtx, defPoly, n, wi, wj)
                val coords = vecMatMul ktR (prodPow, basisMatInv)
              in
                Vector.map (fn rf => toExactPoly ("FunFieldCoreInternal.multTable", rf)) coords
              end)
          end)
      val pRing = PolyCtx.polyRingCtx r
      (* Trace of basis element w_k is sum_l multTable[l][k][l] *)
      val basisTraces =
        Vector.tabulate (n, fn k =>
          let
            fun sumL (l, acc) =
              if l >= n then acc
              else sumL (l + 1, PolyCtx.add r (acc, Vector.sub (Vector.sub (Vector.sub (multTable, l), k), l)))
          in
            sumL (0, emptyPoly ())
          end)
      val traceGram =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            let
              val cij = Vector.sub (Vector.sub (multTable, i), j)
              fun dot (k, acc) =
                if k >= n then acc
                else dot (k + 1, PolyCtx.add r (acc, PolyCtx.mul r (Vector.sub (cij, k), Vector.sub (basisTraces, k))))
            in
              dot (0, emptyPoly ())
            end))
      val traceGramRF = Vector.map (Vector.map (rfracFromPoly baseCtx)) traceGram
      val discRF = MatCtx.det ktCtx traceGramRF
      val discPoly = toExactPoly ("FunFieldCoreInternal.discPoly", discRF)
      val _ = pRing
    in
      {basisMatInv = basisMatInv,
       multTable = multTable,
       traceGram = traceGram,
       discPoly = discPoly}
    end

  (* ---- Nilradical of finite-dimensional commutative algebra A = O / p*O over kappa = K[t]/(p) ---- *)

  fun algMulModP
        (kappaCtx : 'a PolyCtx.poly RingCtx.field_ctx,
         multMod : 'a PolyCtx.poly vector vector vector,
         a : 'a PolyCtx.poly vector,
         b : 'a PolyCtx.poly vector) : 'a PolyCtx.poly vector =
    let
      val kR = #ring kappaCtx
      val n = Vector.length a
      val out = Array.array (n, #zero kR)
      fun loopI i =
        if i >= n then ()
        else
          let val ai = Vector.sub (a, i) in
            if #isZero kR ai then loopI (i + 1)
            else
              let
                val rowI = Vector.sub (multMod, i)
                fun loopJ j =
                  if j >= n then ()
                  else
                    let val bj = Vector.sub (b, j) in
                      if #isZero kR bj then loopJ (j + 1)
                      else
                        let
                          val ab = #mul kR (ai, bj)
                          val cVec = Vector.sub (rowI, j)
                          fun loopK k =
                            if k >= n then ()
                            else
                              let val ck = Vector.sub (cVec, k) in
                                if #isZero kR ck then loopK (k + 1)
                                else
                                  (Array.update (out, k, #add kR (Array.sub (out, k), #mul kR (ab, ck)));
                                   loopK (k + 1))
                              end
                        in
                          loopK 0;
                          loopJ (j + 1)
                        end
                    end
              in
                loopJ 0;
                loopI (i + 1)
              end
          end
      val () = loopI 0
    in
      Array.vector out
    end

  fun algPowModP
        (kappaCtx : 'a PolyCtx.poly RingCtx.field_ctx,
         multMod : 'a PolyCtx.poly vector vector vector,
         oneVec : 'a PolyCtx.poly vector,
         a : 'a PolyCtx.poly vector,
         e : IntInf.int) : 'a PolyCtx.poly vector =
    let
      fun go (base, k, acc) =
        if k = zeroI then acc
        else
          let val acc' = if IntInf.rem (k, twoI) = oneI then algMulModP (kappaCtx, multMod, acc, base) else acc in
            if k = oneI then acc'
            else go (algMulModP (kappaCtx, multMod, base, base), IntInf.quot (k, twoI), acc')
          end
    in
      go (a, e, oneVec)
    end

  fun findIdentityInOrder
        (baseCtx : 'a RingCtx.field_ctx,
         basisMatInv : 'a RatFunc.rfrac MatCtx.mat,
         p : 'a PolyCtx.poly) : 'a PolyCtx.poly vector =
    let
      val r = #ring baseCtx
      val n = Vector.length basisMatInv
      val row0 = Vector.sub (basisMatInv, 0)
    in
      Vector.tabulate (n, fn j =>
        let
          val rf = Vector.sub (row0, j)
          val num = RatFunc.numerator rf
          val den = RatFunc.denominator rf
          val d0 = if polyIsZero den then #one r else Vector.sub (den, 0)
          val pPoly = polyScale r (#inv baseCtx d0, num)
        in
          #2 (PolyCtx.divRem baseCtx (pPoly, p))
        end)
    end

  fun computeNilradical
        (baseCtx : 'a RingCtx.field_ctx,
         ffOpt : 'a RingCtx.finite_field_ctx option,
         p : 'a PolyCtx.poly,
         kappaCtx : 'a PolyCtx.poly RingCtx.field_ctx,
         multMod : 'a PolyCtx.poly vector vector vector,
         traceGram : 'a PolyCtx.poly MatCtx.mat,
         oneMod : 'a PolyCtx.poly vector) : 'a PolyCtx.poly MatCtx.mat =
    let
      val r = #ring baseCtx
      val kR = #ring kappaCtx
      val n = Vector.length traceGram
      val charP = #characteristic r
    in
      if charP = zeroI then
        let
          val tMod = Vector.map (Vector.map (fn g => #2 (PolyCtx.divRem baseCtx (g, p)))) traceGram
        in
          MatCtx.ker kappaCtx tMod
        end
      else
        case ffOpt of
          SOME ffCtx =>
            let
              val pChar = #prime ffCtx
              val dKappa = (#degree ffCtx) * PolyCtx.degree p
              fun findJ (j, pPow) =
                if IntInf.>= (pPow, IntInf.fromInt n) then (j, pPow)
                else findJ (j + 1, IntInf.* (pPow, pChar))
              val (jExp, pPowJ) = findJ (1, pChar)
              val invFrobExp0 = (~jExp) mod dKappa
              val invFrobExp = if invFrobExp0 < 0 then invFrobExp0 + dKappa else invFrobExp0
              val invFrobPow = intInfPow (pChar, invFrobExp)
              fun invFrob (c : 'a PolyCtx.poly) : 'a PolyCtx.poly =
                if polyIsZero c orelse invFrobExp = 0 then c
                else PolyCtx.powMod baseCtx (c, invFrobPow, p)
              val mPrime =
                Vector.tabulate (n, fn i =>
                  let
                    val ei = Vector.tabulate (n, fn l => if l = i then #one kR else #zero kR)
                    val powVec = algPowModP (kappaCtx, multMod, oneMod, ei, pPowJ)
                  in
                    Vector.map invFrob powVec
                  end)
            in
              MatCtx.ker kappaCtx mPrime
            end
        | NONE =>
            if IntInf.> (charP, IntInf.fromInt n) then
              let
                val tMod = Vector.map (Vector.map (fn g => #2 (PolyCtx.divRem baseCtx (g, p)))) traceGram
              in
                MatCtx.ker kappaCtx tMod
              end
            else
              MathError.raiseError (MathError.Unsupported, "FunFieldCoreInternal.computeNilradical",
                "positive-characteristic nilradical requires a finite field context when char <= degree")
    end

  (* ---- Round-2 p-maximal order enlargement over K[t] ---- *)

  fun round2AtPrime
        (bdg : FunFieldBudget.t,
         baseCtx : 'a RingCtx.field_ctx,
         ffOpt : 'a RingCtx.finite_field_ctx option,
         defPoly : 'a RatFunc.rfrac PolyCtx.poly,
         initBasisMat : 'a RatFunc.rfrac MatCtx.mat,
         p0 : 'a PolyCtx.poly)
        : {basisMat : 'a RatFunc.rfrac MatCtx.mat,
           basisMatInv : 'a RatFunc.rfrac MatCtx.mat,
           discPoly : 'a PolyCtx.poly,
           indexFactor : 'a PolyCtx.poly} =
    let
      val r = #ring baseCtx
      val ktCtx = RatFunc.fieldCtx baseCtx
      val polyEuc = PolyCtx.polyEuclideanCtx baseCtx
      val p = PolyCtx.makeMonic baseCtx (PolyCtx.normalize r p0)
      val n = Vector.length initBasisMat
      val kappaCtx = PolyCtx.algExtFieldCtx baseCtx (p, "a")
      val pSq = PolyCtx.mul r (p, p)
      fun loop (iter : int, curBasis : 'a RatFunc.rfrac MatCtx.mat, curIdx : 'a PolyCtx.poly) =
        let
          val () = FunFieldBudget.checkOrderIters (bdg, "FunOrder.pMaximalOrder", iter)
          val {basisMatInv, multTable, traceGram, discPoly} =
            computeOrderStructure (baseCtx, defPoly, curBasis)
          val (_, discRem) = PolyCtx.divRem baseCtx (discPoly, pSq)
        in
          if not (polyIsZero discRem) then
            {basisMat = curBasis, basisMatInv = basisMatInv, discPoly = discPoly, indexFactor = curIdx}
          else
            let
              val multMod =
                Vector.map (Vector.map (Vector.map (fn g => #2 (PolyCtx.divRem baseCtx (g, p))))) multTable
              val oneMod = findIdentityInOrder (baseCtx, basisMatInv, p)
              val nilBasis = computeNilradical (baseCtx, ffOpt, p, kappaCtx, multMod, traceGram, oneMod)
              val rDim = Vector.length nilBasis
              (* Build I_p = nilBasis + p * O in O-basis via row-HNF over K[t] *)
              val ipRows =
                Vector.tabulate (rDim + n, fn i =>
                  if i < rDim then Vector.sub (nilBasis, i)
                  else Vector.tabulate (n, fn j => if j = i - rDim then p else emptyPoly ()))
              val {h = hFull, ...} = MatCtx.hnfEuclidean polyEuc ipRows
              val hI = Vector.tabulate (n, fn i => Vector.sub (hFull, i))
              val hIRF = Vector.map (Vector.map (rfracFromPoly baseCtx)) hI
              val hIInv =
                case MatCtx.invOpt ktCtx hIRF of
                  SOME invM => invM
                | NONE => MathError.raiseError (MathError.Singular, "FunOrder.pMaximalOrder",
                    "p-radical HNF matrix is singular")
              val ktR = #ring ktCtx
              (* Compute n x n^2 matrix C over kappa for alpha * I_p <= p * I_p *)
              val cMat =
                Vector.tabulate (n, fn i =>
                  let
                    val rowArr = Array.array (n * n, emptyPoly ())
                    val mRowI = Vector.sub (multTable, i)
                    fun loopJ j =
                      if j >= n then ()
                      else
                        let
                          val betaJ = Vector.sub (hI, j)
                          (* w_i * beta_j in O-basis *)
                          val prodO =
                            Vector.tabulate (n, fn k =>
                              let
                                fun sumL (l, acc) =
                                  if l >= n then acc
                                  else
                                    let val bl = Vector.sub (betaJ, l) in
                                      if polyIsZero bl then sumL (l + 1, acc)
                                      else sumL (l + 1,
                                        PolyCtx.add r (acc, PolyCtx.mul r (bl, Vector.sub (Vector.sub (mRowI, l), k))))
                                    end
                              in
                                sumL (0, emptyPoly ())
                              end)
                          val prodORF = Vector.map (rfracFromPoly baseCtx) prodO
                          val coordsI = vecMatMul ktR (prodORF, hIInv)
                          fun fillK k =
                            if k >= n then ()
                            else
                              let
                                val rf = Vector.sub (coordsI, k)
                                val polyK =
                                  if rfracIsZero rf then emptyPoly ()
                                  else
                                    let val d = RatFunc.denominator rf in
                                      if PolyCtx.degree d = 0 then
                                        polyScale r (#inv baseCtx (Vector.sub (d, 0)), RatFunc.numerator rf)
                                      else
                                        MathError.raiseError (MathError.Domain, "FunOrder.pMaximalOrder",
                                          "non-integral coordinate in p-radical multiplication")
                                    end
                              in
                                Array.update (rowArr, j * n + k, #2 (PolyCtx.divRem baseCtx (polyK, p)));
                                fillK (k + 1)
                              end
                        in
                          fillK 0;
                          loopJ (j + 1)
                        end
                    val () = loopJ 0
                  in
                    Array.vector rowArr
                  end)
              val kerMat = MatCtx.ker kappaCtx cMat
              val sDim = Vector.length kerMat
            in
              if sDim = 0 then
                {basisMat = curBasis, basisMatInv = basisMatInv, discPoly = discPoly, indexFactor = curIdx}
              else
                let
                  val enlargeRows =
                    Vector.tabulate (n + sDim, fn i =>
                      if i < n then Vector.tabulate (n, fn j => if j = i then p else emptyPoly ())
                      else Vector.sub (kerMat, i - n))
                  val {h = hEnlFull, ...} = MatCtx.hnfEuclidean polyEuc enlargeRows
                  val hEnl = Vector.tabulate (n, fn i => Vector.sub (hEnlFull, i))
                  val invPRF = RatFunc.make baseCtx (onePoly baseCtx, p)
                  val hEnlScaled = Vector.map (Vector.map (fn g =>
                    RatFunc.mul baseCtx (rfracFromPoly baseCtx g, invPRF))) hEnl
                  val nextBasis = MatCtx.mul ktR (hEnlScaled, curBasis)
                  val nextIdx = PolyCtx.mul r (curIdx, polyPow r (p, sDim))
                in
                  loop (iter + 1, nextBasis, nextIdx)
                end
            end
        end
    in
      loop (0, initBasisMat, onePoly baseCtx)
    end

  (* ---- Maximal order over K[x] (all primes dividing disc^2) or K[u] (at u = 0) ---- *)

  fun maximalOrderCore
        (bdg : FunFieldBudget.t,
         baseCtx : 'a RingCtx.field_ctx,
         ffOpt : 'a RingCtx.finite_field_ctx option,
         factorBaseOpt : ('a PolyCtx.poly -> 'a * ('a PolyCtx.poly * int) list) option,
         defPoly : 'a RatFunc.rfrac PolyCtx.poly,
         isInfinite : bool)
        : {basisMat : 'a RatFunc.rfrac MatCtx.mat,
           basisMatInv : 'a RatFunc.rfrac MatCtx.mat,
           discPoly : 'a PolyCtx.poly,
           indexPoly : 'a PolyCtx.poly} =
    let
      val r = #ring baseCtx
      val ktCtx = RatFunc.fieldCtx baseCtx
      val ktR = #ring ktCtx
      val n = PolyCtx.degree defPoly
      val idBasis = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then #one ktR else #zero ktR))
    in
      if isInfinite then
        let
          val uPoly = xPoly baseCtx
          val {basisMat, basisMatInv, discPoly, indexFactor} =
            round2AtPrime (bdg, baseCtx, ffOpt, defPoly, idBasis, uPoly)
        in
          {basisMat = basisMat, basisMatInv = basisMatInv, discPoly = discPoly, indexPoly = indexFactor}
        end
      else
        let
          val {basisMatInv = inv0, discPoly = disc0, ...} =
            computeOrderStructure (baseCtx, defPoly, idBasis)
        in
          if polyIsZero disc0 then
            MathError.raiseError (MathError.Singular, "FunOrder.maximalOrderFinite",
              "inseparable or singular defining polynomial has zero discriminant")
          else if PolyCtx.degree disc0 <= 1 then
            {basisMat = idBasis, basisMatInv = inv0, discPoly = disc0, indexPoly = onePoly baseCtx}
          else
            let
              val sqfParts =
                case ffOpt of
                  SOME ffCtx => PolyCtx.factorSqf ffCtx disc0
                | NONE => PolyCtx.factorSqfField baseCtx disc0
              val multiParts = List.filter (fn (_, e) => e >= 2) sqfParts
            in
              case multiParts of
                [] => {basisMat = idBasis, basisMatInv = inv0, discPoly = disc0, indexPoly = onePoly baseCtx}
              | _ =>
                  let
                    val primesToCheck =
                      let
                        fun factorPart (g, _) =
                          if PolyCtx.degree g = 1 then [PolyCtx.makeMonic baseCtx g]
                          else
                            case factorBaseOpt of
                              SOME fFn => List.map #1 (#2 (fFn g))
                            | NONE =>
                                (case ffOpt of
                                   SOME ffCtx => List.map #1 (#2 (PolyCtx.factorFiniteField ffCtx g))
                                 | NONE =>
                                     MathError.raiseError (MathError.Unsupported, "FunOrder.maximalOrderFinite",
                                       "discriminant has non-linear repeated factor and no base factorizer is attached"))
                      in
                        List.concat (List.map factorPart multiParts)
                      end
                    fun step (p, (curB, curInv, curD, curIdx)) =
                      let
                        val res = round2AtPrime (bdg, baseCtx, ffOpt, defPoly, curB, p)
                      in
                        (#basisMat res, #basisMatInv res, #discPoly res,
                         PolyCtx.mul r (curIdx, #indexFactor res))
                      end
                    val (finalB, finalInv, finalD, finalIdx) =
                      List.foldl step (idBasis, inv0, disc0, onePoly baseCtx) primesToCheck
                  in
                    {basisMat = finalB, basisMatInv = finalInv, discPoly = finalD, indexPoly = finalIdx}
                  end
            end
        end
    end

  (* ---- Popov / Hess row reduction at infinity & exact constant field ---- *)

  (* Given finite maximal order basis (over K[x]) and infinite maximal order basis (over K[u], u = 1/x),
     computes the K-basis of K_tilde = O_{F,fin} cap O_{F,oo} in the finite power basis 1, y_int, ..., y_int^(n-1). *)
  fun computeExactConstantFieldCore
        (bdg : FunFieldBudget.t,
         baseCtx : 'a RingCtx.field_ctx,
         intDefPoly : 'a RatFunc.rfrac PolyCtx.poly,
         infScaleExp : int,
         finBasisMat : 'a RatFunc.rfrac MatCtx.mat,
         infBasisMatInv : 'a RatFunc.rfrac MatCtx.mat)
        : {constDeg : int,
           basisIntCoords : 'a RatFunc.rfrac vector vector} =
    let
      val r = #ring baseCtx
      val ktCtx = RatFunc.fieldCtx baseCtx
      val ktR = #ring ktCtx
      val n = Vector.length finBasisMat
      (* Express each row of finBasisMat (in 1, y_int, ..., y_int^(n-1) over K(x))
         in the infinite power basis 1, y_oo, ..., y_oo^(n-1) over K(u),
         multiply by infBasisMatInv(u), and convert back to K(x) via u = 1/x!
         Recall y_int^i = u^(-k*i) * y_oo^i. *)
      fun xPowNeg (e : int) : 'a RatFunc.rfrac =
        if e = 0 then rfracOne baseCtx
        else if e > 0 then RatFunc.make baseCtx (polyPow r (xPoly baseCtx, e), onePoly baseCtx)
        else RatFunc.make baseCtx (onePoly baseCtx, polyPow r (xPoly baseCtx, ~e))
      val finInInfCoords : 'a RatFunc.rfrac MatCtx.mat =
        Vector.tabulate (n, fn i =>
          let
            val rowX = Vector.sub (finBasisMat, i)
            (* In K(u), coordinate j of y_oo^j is rowX[j](1/u) * u^(-k*j) *)
            val rowU = Vector.tabulate (n, fn j =>
              let
                val rfU = rfracInvertVar baseCtx (Vector.sub (rowX, j))
                val shiftU = xPowNeg (~(infScaleExp * j))
              in
                RatFunc.mul baseCtx (rfU, shiftU)
              end)
            val coordsInInfOrderU = vecMatMul ktR (rowU, infBasisMatInv)
          in
            (* Convert each entry back to K(x) via u |-> 1/x *)
            Vector.map (rfracInvertVar baseCtx) coordsInInfOrderU
          end)
      fun rowDegInf (row : 'a RatFunc.rfrac vector) : int option =
        Vector.foldl (fn (rf, acc) =>
          if rfracIsZero rf then acc
          else
            let val d = ~ (rfracValAtInf rf) in
              case acc of
                NONE => SOME d
              | SOME cur => SOME (Int.max (cur, d))
            end) NONE row
      fun rowLeadInf (row : 'a RatFunc.rfrac vector, degOpt : int option) : 'a vector =
        case degOpt of
          NONE => Vector.tabulate (n, fn _ => #zero r)
        | SOME d =>
            Vector.tabulate (n, fn j =>
              let val rf = Vector.sub (row, j) in
                if rfracIsZero rf then #zero r
                else if ~ (rfracValAtInf rf) = d then polyLead r (RatFunc.numerator rf)
                else #zero r
              end)
      val idU = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then onePoly baseCtx else emptyPoly ()))
      fun reduceLoop (iter : int, tMat : 'a RatFunc.rfrac MatCtx.mat, uMat : 'a PolyCtx.poly MatCtx.mat) =
        let
          val () = FunFieldBudget.checkOrderIters (bdg, "AlgFunField.exactConstantField", iter)
          val degs = Vector.tabulate (n, fn i =>
            case rowDegInf (Vector.sub (tMat, i)) of
              SOME d => d
            | NONE => MathError.raiseError (MathError.Singular, "AlgFunField.exactConstantField",
                "zero row in lattice reduction"))
          val leadMat = Vector.tabulate (n, fn i =>
            rowLeadInf (Vector.sub (tMat, i), SOME (Vector.sub (degs, i))))
          val ker = MatCtx.ker baseCtx leadMat
        in
          if Vector.length ker = 0 then (degs, uMat)
          else
            let
              val cVec = Vector.sub (ker, 0)
              (* Pick k with c_k <> 0 maximizing degs[k] *)
              fun findMax (i, bestOpt) =
                if i >= n then
                  (case bestOpt of
                     SOME k => k
                   | NONE => MathError.raiseError (MathError.Singular, "AlgFunField.exactConstantField",
                       "zero kernel vector in Popov reduction"))
                else if #isZero r (Vector.sub (cVec, i)) then findMax (i + 1, bestOpt)
                else
                  case bestOpt of
                    NONE => findMax (i + 1, SOME i)
                  | SOME bestK =>
                      if Vector.sub (degs, i) > Vector.sub (degs, bestK) then findMax (i + 1, SOME i)
                      else findMax (i + 1, bestOpt)
              val k = findMax (0, NONE)
              val dk = Vector.sub (degs, k)
              val invCk = #inv baseCtx (Vector.sub (cVec, k))
              val newTRow =
                Vector.tabulate (n, fn j =>
                  let
                    fun sumI (i, acc) =
                      if i >= n then acc
                      else if i = k orelse #isZero r (Vector.sub (cVec, i)) then sumI (i + 1, acc)
                      else
                        let
                          val ratio = #mul r (Vector.sub (cVec, i), invCk)
                          val shift = polyScale r (ratio, polyPow r (xPoly baseCtx, dk - Vector.sub (degs, i)))
                          val term = RatFunc.mul baseCtx (rfracFromPoly baseCtx shift, Vector.sub (Vector.sub (tMat, i), j))
                        in
                          sumI (i + 1, RatFunc.add baseCtx (acc, term))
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
                          val shift = polyScale r (ratio, polyPow r (xPoly baseCtx, dk - Vector.sub (degs, i)))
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
      val (finalDegs, finalU) = reduceLoop (0, finInInfCoords, idU)
      (* Reconstruct reduced basis elements in 1, y_int, ..., y_int^(n-1) *)
      val finalURF = Vector.map (Vector.map (rfracFromPoly baseCtx)) finalU
      val redFinBasis = MatCtx.mul ktR (finalURF, finBasisMat)
      fun collectBasis (i, acc) =
        if i >= n then Vector.fromList (List.rev acc)
        else
          let val di = Vector.sub (finalDegs, i) in
            if di > 0 then collectBasis (i + 1, acc)
            else
              let
                val wi = Vector.sub (redFinBasis, i)
                fun addPowers (m, a) =
                  if m > ~di then a
                  else
                    let
                      val xm = rfracFromPoly baseCtx (polyPow r (xPoly baseCtx, m))
                      val elem = Vector.map (fn c => RatFunc.mul baseCtx (xm, c)) wi
                    in
                      addPowers (m + 1, elem :: a)
                    end
              in
                collectBasis (i + 1, addPowers (0, acc))
              end
          end
      val basisVecs = collectBasis (0, [])
      val _ = intDefPoly
    in
      {constDeg = Vector.length basisVecs, basisIntCoords = basisVecs}
    end

  (* ---- Prime ideal decomposition of p(t) * O in a p-maximal order ---- *)

  fun decomposePrimeCore
        (baseCtx : 'a RingCtx.field_ctx,
         ffOpt : 'a RingCtx.finite_field_ctx option,
         factorExt : 'a PolyCtx.poly * 'a PolyCtx.poly PolyCtx.poly
                     -> 'a PolyCtx.poly * ('a PolyCtx.poly PolyCtx.poly * int) list,
         defPoly : 'a RatFunc.rfrac PolyCtx.poly,
         basisMat : 'a RatFunc.rfrac MatCtx.mat,
         basisMatInv : 'a RatFunc.rfrac MatCtx.mat,
         multTable : 'a PolyCtx.poly vector vector vector,
         traceGram : 'a PolyCtx.poly MatCtx.mat,
         p0 : 'a PolyCtx.poly)
        : {hnf : 'a PolyCtx.poly MatCtx.mat,
           basePoly : 'a PolyCtx.poly,
           ramIndex : int,
           inertiaDeg : int,
           uniformizerPow : 'a RatFunc.rfrac vector,
           antiUniformizerPow : 'a RatFunc.rfrac vector} list =
    let
      val r = #ring baseCtx
      val ktCtx = RatFunc.fieldCtx baseCtx
      val ktR = #ring ktCtx
      val polyEuc = PolyCtx.polyEuclideanCtx baseCtx
      val p = PolyCtx.makeMonic baseCtx (PolyCtx.normalize r p0)
      val dP = PolyCtx.degree p
      val n = Vector.length basisMat
      val kappaCtx = PolyCtx.algExtFieldCtx baseCtx (p, "a")
      val kR = #ring kappaCtx
      val multMod =
        Vector.map (Vector.map (Vector.map (fn g => #2 (PolyCtx.divRem baseCtx (g, p))))) multTable
      val oneMod = findIdentityInOrder (baseCtx, basisMatInv, p)
      val nilBasis = computeNilradical (baseCtx, ffOpt, p, kappaCtx, multMod, traceGram, oneMod)
      val nilDim = Vector.length nilBasis
      val barDim = n - nilDim
      (* Build quotient A_bar = A / N using non-pivot columns of RREF(nilBasis) *)
      val {echelon = nilRref, pivots = nilPivs, ...} =
        if nilDim = 0 then
          {echelon = Vector.fromList [], transform = Vector.fromList [], pivots = Vector.fromList [], rank = 0}
        else
          MatCtx.echelonForm kappaCtx nilBasis
      val isNilPiv =
        let
          val arr = Array.array (n, false)
          val () = Vector.app (fn j => Array.update (arr, j, true)) nilPivs
        in
          Array.vector arr
        end
      val barCols =
        let
          fun go (j, acc) =
            if j >= n then Vector.fromList (List.rev acc)
            else if Vector.sub (isNilPiv, j) then go (j + 1, acc)
            else go (j + 1, j :: acc)
        in
          go (0, [])
        end
      fun projToBar (v : 'a PolyCtx.poly vector) : 'a PolyCtx.poly vector =
        let
          val arr = Array.tabulate (n, fn j => Vector.sub (v, j))
          fun reduceRow i =
            if i >= nilDim then ()
            else
              let
                val pivCol = Vector.sub (nilPivs, i)
                val factor = Array.sub (arr, pivCol)
              in
                if #isZero kR factor then reduceRow (i + 1)
                else
                  let
                    val rRow = Vector.sub (nilRref, i)
                    fun subCol j =
                      if j >= n then ()
                      else
                        (Array.update (arr, j, #sub kR (Array.sub (arr, j), #mul kR (factor, Vector.sub (rRow, j))));
                         subCol (j + 1))
                  in
                    subCol pivCol;
                    reduceRow (i + 1)
                  end
              end
          val () = reduceRow 0
        in
          Vector.tabulate (barDim, fn idx => Array.sub (arr, Vector.sub (barCols, idx)))
        end
      fun liftFromBar (vBar : 'a PolyCtx.poly vector) : 'a PolyCtx.poly vector =
        let
          val arr = Array.array (n, #zero kR)
          val () = Vector.appi (fn (idx, c) => Array.update (arr, Vector.sub (barCols, idx), c)) vBar
        in
          Array.vector arr
        end
      val barMult =
        Vector.tabulate (barDim, fn i =>
          let val li = liftFromBar (Vector.tabulate (barDim, fn a => if a = i then #one kR else #zero kR)) in
            Vector.tabulate (barDim, fn j =>
              let val lj = liftFromBar (Vector.tabulate (barDim, fn a => if a = j then #one kR else #zero kR)) in
                projToBar (algMulModP (kappaCtx, multMod, li, lj))
              end)
          end)
      val barOne = projToBar oneMod
      fun barMul (a, b) = algMulModP (kappaCtx, barMult, a, b)
      fun barAdd (a, b) = Vector.tabulate (barDim, fn i => #add kR (Vector.sub (a, i), Vector.sub (b, i)))
      fun barSub (a, b) = Vector.tabulate (barDim, fn i => #sub kR (Vector.sub (a, i), Vector.sub (b, i)))
      fun barScale (c, a) = Vector.map (fn ai => #mul kR (c, ai)) a
      fun barPow (oneB, a, e) = algPowModP (kappaCtx, barMult, oneB, a, e)
      fun barEvalPoly (oneB : 'a PolyCtx.poly vector, poly : 'a PolyCtx.poly PolyCtx.poly, u : 'a PolyCtx.poly vector)
            : 'a PolyCtx.poly vector =
        let
          val deg = PolyCtx.degree poly
          val zeroB = Vector.tabulate (barDim, fn _ => #zero kR)
          fun go (k, acc) =
            if k < 0 then acc
            else
              let val term = barScale (Vector.sub (poly, k), oneB) in
                go (k - 1, barAdd (barMul (acc, u), term))
              end
        in
          go (deg, zeroB)
        end
      (* Minimal polynomial of u in subalgebra B (with identity eB and dim s) over kappa *)
      fun minPolyInSub (eB : 'a PolyCtx.poly vector, s : int, u : 'a PolyCtx.poly vector)
            : 'a PolyCtx.poly PolyCtx.poly =
        let
          fun buildPows (k, cur, rowsRev) =
            if k > s then
              MathError.raiseError (MathError.Singular, "FunOrder.decomposePrime",
                "minimal polynomial exceeded subalgebra dimension")
            else
              let
                val rows = Vector.fromList (List.rev (cur :: rowsRev))
                val ker = MatCtx.ker kappaCtx rows
              in
                if Vector.length ker > 0 then
                  let
                    val rel = Vector.sub (ker, 0)
                  in
                    PolyCtx.makeMonic kappaCtx (PolyCtx.normalize kR rel)
                  end
                else
                  buildPows (k + 1, barMul (cur, u), cur :: rowsRev)
              end
        in
          buildPows (0, eB, [])
        end
      fun isScalarMultiple (eB : 'a PolyCtx.poly vector, u : 'a PolyCtx.poly vector) : bool =
        let
          fun findNz i =
            if i >= barDim then ~1
            else if not (#isZero kR (Vector.sub (eB, i))) then i
            else findNz (i + 1)
          val idx = findNz 0
        in
          if idx < 0 then true
          else
            let
              val c = #divF kappaCtx (Vector.sub (u, idx), Vector.sub (eB, idx))
              fun chk i =
                if i >= barDim then true
                else #equal kR (Vector.sub (u, i), #mul kR (c, Vector.sub (eB, i))) andalso chk (i + 1)
            in
              chk 0
            end
        end
      fun splitByPoly (subBasis : 'a PolyCtx.poly MatCtx.mat,
                       eB : 'a PolyCtx.poly vector,
                       u : 'a PolyCtx.poly vector,
                       mPoly : 'a PolyCtx.poly PolyCtx.poly,
                       factors : 'a PolyCtx.poly PolyCtx.poly list)
            : ('a PolyCtx.poly MatCtx.mat * 'a PolyCtx.poly vector) list =
        List.map (fn hi =>
          let
            val (gi, _) = PolyCtx.divRem kappaCtx (mPoly, hi)
            val {g, v, ...} = PolyCtx.gcdExt kappaCtx (hi, gi)
            val invG = #inv kappaCtx (Vector.sub (g, 0))
            val vScaled = Vector.map (fn c => #mul kR (invG, c)) v
            val idempPoly = PolyCtx.mul kR (vScaled, gi)
            val ei = barEvalPoly (eB, idempPoly, u)
            val prodRows = Vector.map (fn row => barMul (ei, row)) subBasis
            val nextBasis = MatCtx.image kappaCtx prodRows
          in
            (nextBasis, ei)
          end) factors
      (* Decompose commutative semisimple subalgebra (subBasis, eB) into field components (f_r, e_r) *)
      fun splitAlgebra (subBasis : 'a PolyCtx.poly MatCtx.mat, eB : 'a PolyCtx.poly vector)
            : (int * 'a PolyCtx.poly vector) list =
        let
          val s = Vector.length subBasis
        in
          if s = 1 then [(1, eB)]
          else
            case ffOpt of
              SOME ffCtx =>
                let
                  val qKappa = intInfPow (#order ffCtx, dP)
                  val frobRows = Vector.tabulate (s, fn i =>
                    let val bi = Vector.sub (subBasis, i) in
                      barSub (barPow (eB, bi, qKappa), bi)
                    end)
                  val ker = MatCtx.ker kappaCtx frobRows
                  val numFields = Vector.length ker
                in
                  if numFields <= 1 then [(s, eB)]
                  else
                    let
                      fun pickNonScalar i =
                        if i >= numFields then
                          MathError.raiseError (MathError.Singular, "FunOrder.decomposePrime",
                            "failed to find splitting element in Berlekamp subalgebra")
                        else
                          let val cand = vecMatMul kR (Vector.sub (ker, i), subBasis) in
                            if isScalarMultiple (eB, cand) then pickNonScalar (i + 1)
                            else cand
                          end
                      val u = pickNonScalar 0
                      val mPoly = minPolyInSub (eB, s, u)
                      val (_, facs) = factorExt (p, mPoly)
                      val irreds = List.map #1 facs
                      val parts = splitByPoly (subBasis, eB, u, mPoly, irreds)
                    in
                      List.concat (List.map splitAlgebra parts)
                    end
                end
            | NONE =>
                let
                  fun tryCandidate (u : 'a PolyCtx.poly vector)
                        : (int * 'a PolyCtx.poly vector) list option =
                    if isScalarMultiple (eB, u) then NONE
                    else
                      let
                        val mPoly = minPolyInSub (eB, s, u)
                        val (_, facs) = factorExt (p, mPoly)
                        val irreds = List.map #1 facs
                      in
                        if List.length irreds > 1 then
                          SOME (List.concat (List.map splitAlgebra (splitByPoly (subBasis, eB, u, mPoly, irreds))))
                        else if PolyCtx.degree mPoly = s then
                          SOME [(s, eB)]
                        else
                          NONE
                      end
                  fun tryBasis i =
                    if i >= s then NONE
                    else
                      case tryCandidate (Vector.sub (subBasis, i)) of
                        SOME res => SOME res
                      | NONE => tryBasis (i + 1)
                  fun tryCombos (k : int) =
                    if k > 200 then
                      MathError.raiseError (MathError.Budget, "FunOrder.decomposePrime",
                        "failed to split semisimple algebra over residue field")
                    else
                      let
                        (* Deterministic linear combination sum_i (k+1)^i * b_i *)
                        val kScalar = #fromInt kR (IntInf.fromInt k)
                        fun build (i, cPow, acc) =
                          if i >= s then acc
                          else build (i + 1, #mul kR (cPow, kScalar),
                                      barAdd (acc, barScale (cPow, Vector.sub (subBasis, i))))
                        val zeroB = Vector.tabulate (barDim, fn _ => #zero kR)
                        val cand = build (0, #one kR, zeroB)
                      in
                        case tryCandidate cand of
                          SOME res => res
                        | NONE => tryCombos (k + 1)
                      end
                in
                  case tryBasis 0 of
                    SOME res => res
                  | NONE => tryCombos 1
                end
        end
      val fullBarBasis = Vector.tabulate (barDim, fn i =>
        Vector.tabulate (barDim, fn j => if i = j then #one kR else #zero kR))
      val fieldComponents = splitAlgebra (fullBarBasis, barOne)
      val numComps = List.length fieldComponents
      fun orderToPow (v : 'a PolyCtx.poly vector) : 'a RatFunc.rfrac vector =
        vecMatMul ktR (Vector.map (rfracFromPoly baseCtx) v, basisMat)
      fun isOrderIntegralPow (aPow : 'a RatFunc.rfrac vector) : bool =
        let val coords = vecMatMul ktR (aPow, basisMatInv) in
          Vector.all (fn rf => rfracIsZero rf orelse PolyCtx.degree (RatFunc.denominator rf) = 0) coords
        end
      fun valUsingTau (tauPow : 'a RatFunc.rfrac vector, alphaPow : 'a RatFunc.rfrac vector) : int =
        let
          val coords = vecMatMul ktR (alphaPow, basisMatInv)
          val (den, _) = clearVecDenom baseCtx coords
          val (vDenP, _) = polySplitAt baseCtx (den, p)
          val denRF = rfracFromPoly baseCtx den
          val intPow = Vector.map (fn c => RatFunc.mul baseCtx (c, denRF)) alphaPow
          fun countInt (cur, acc) =
            let val next = algMulVec (ktCtx, defPoly, n, cur, tauPow) in
              if isOrderIntegralPow next then countInt (next, acc + 1) else acc
            end
          val vInt = countInt (intPow, 0)
        in
          if vDenP = 0 then vInt
          else
            let
              val pPow = Vector.tabulate (n, fn i => if i = 0 then rfracFromPoly baseCtx p else rfracZero baseCtx)
              val eP = countInt (pPow, 0)
            in
              vInt - vDenP * eP
            end
        end
      val pPowElem = Vector.tabulate (n, fn i => if i = 0 then rfracFromPoly baseCtx p else rfracZero baseCtx)
      val onePowElem = Vector.tabulate (n, fn i => if i = 0 then rfracOne baseCtx else rfracZero baseCtx)
      fun buildFactor (fDeg : int, eBar : 'a PolyCtx.poly vector) =
        let
          val complIdemp = barSub (barOne, eBar)
          val idealBarRows =
            if numComps = 1 then Vector.fromList []
            else MatCtx.image kappaCtx (Vector.map (fn row => barMul (complIdemp, row)) fullBarBasis)
          val liftedIdealRows = Vector.map liftFromBar idealBarRows
          val r1 = Vector.length liftedIdealRows
          val genRows =
            Vector.tabulate (r1 + nilDim + n, fn i =>
              if i < r1 then Vector.sub (liftedIdealRows, i)
              else if i < r1 + nilDim then Vector.sub (nilBasis, i - r1)
              else Vector.tabulate (n, fn j => if j = i - r1 - nilDim then p else emptyPoly ()))
          val {h = hFull, ...} = MatCtx.hnfEuclidean polyEuc genRows
          val hP = Vector.tabulate (n, fn i => Vector.sub (hFull, i))
          (* Compute anti-uniformizer tau in P^-1 \ O via left kernel of alpha * P <= p * O *)
          val colonMat =
            Vector.tabulate (n, fn i =>
              let
                val rowArr = Array.array (n * n, emptyPoly ())
                val mRowI = Vector.sub (multTable, i)
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val betaJ = Vector.sub (hP, j)
                      fun loopK k =
                        if k >= n then ()
                        else
                          let
                            fun sumL (l, acc) =
                              if l >= n then acc
                              else
                                let val bl = Vector.sub (betaJ, l) in
                                  if polyIsZero bl then sumL (l + 1, acc)
                                  else sumL (l + 1,
                                    PolyCtx.add r (acc, PolyCtx.mul r (bl, Vector.sub (Vector.sub (mRowI, l), k))))
                                end
                          in
                            Array.update (rowArr, j * n + k, #2 (PolyCtx.divRem baseCtx (sumL (0, emptyPoly ()), p)));
                            loopK (k + 1)
                          end
                    in
                      loopK 0;
                      loopJ (j + 1)
                    end
                val () = loopJ 0
              in
                Array.vector rowArr
              end)
          val colonKer = MatCtx.ker kappaCtx colonMat
          val _ =
            if Vector.length colonKer = 0 then
              MathError.raiseError (MathError.Singular, "FunOrder.decomposePrime",
                "failed to find anti-uniformizer for prime ideal")
            else ()
          val invPRF = RatFunc.make baseCtx (onePoly baseCtx, p)
          val tauOrderVec = Vector.sub (colonKer, 0)
          val tauPow = Vector.map (fn c => RatFunc.mul baseCtx (c, invPRF)) (orderToPow tauOrderVec)
          val eRam = valUsingTau (tauPow, pPowElem)
          (* Find a basis element pi0 of P with v_P(pi0) = 1 *)
          fun findUnif i =
            if i >= n then
              MathError.raiseError (MathError.Singular, "FunOrder.decomposePrime",
                "failed to find local uniformizer in prime ideal basis")
            else
              let val cand = orderToPow (Vector.sub (hP, i)) in
                if valUsingTau (tauPow, cand) = 1 then cand else findUnif (i + 1)
              end
          val pi0 = findUnif 0
          (* Make uniformizer coprime to all other primes Q | p: pi = pi0 * u + (1 - u)^2 *)
          val unifPow =
            if numComps = 1 then pi0
            else
              let
                val uPow = orderToPow (liftFromBar eBar)
                val vPow = Vector.tabulate (n, fn i => RatFunc.sub baseCtx (Vector.sub (onePowElem, i), Vector.sub (uPow, i)))
                val vSq = algMulVec (ktCtx, defPoly, n, vPow, vPow)
                val pi0u = algMulVec (ktCtx, defPoly, n, pi0, uPow)
              in
                Vector.tabulate (n, fn i => RatFunc.add baseCtx (Vector.sub (pi0u, i), Vector.sub (vSq, i)))
              end
        in
          {hnf = hP,
           basePoly = p,
           ramIndex = eRam,
           inertiaDeg = fDeg,
           uniformizerPow = unifPow,
           antiUniformizerPow = tauPow}
        end
      val results = List.map buildFactor fieldComponents
      val efSum = List.foldl (fn (fac, acc) => acc + (#ramIndex fac) * (#inertiaDeg fac)) 0 results
      val () =
        if efSum <> n then
          MathError.raiseError (MathError.Singular, "FunOrder.decomposePrime",
            "fundamental identity sum e_i * f_i = n failed ("
            ^ Int.toString efSum ^ " <> " ^ Int.toString n ^ ")")
        else ()
      fun cmpHnf (h1 : 'a PolyCtx.poly MatCtx.mat, h2 : 'a PolyCtx.poly MatCtx.mat) : order =
        let
          fun loopI i =
            if i >= n then EQUAL
            else
              let
                val r1 = Vector.sub (h1, i)
                val r2 = Vector.sub (h2, i)
                fun loopJ j =
                  if j >= n then loopI (i + 1)
                  else
                    case polyCompare r (Vector.sub (r1, j), Vector.sub (r2, j)) of
                      EQUAL => loopJ (j + 1)
                    | ord => ord
              in
                loopJ 0
              end
        in
          loopI 0
        end
      type prime_fac =
        {hnf : 'a PolyCtx.poly MatCtx.mat,
         basePoly : 'a PolyCtx.poly,
         ramIndex : int,
         inertiaDeg : int,
         uniformizerPow : 'a RatFunc.rfrac vector,
         antiUniformizerPow : 'a RatFunc.rfrac vector}
      fun insertSorted (x : prime_fac, []) = [x]
        | insertSorted (x : prime_fac, (y : prime_fac) :: ys) =
            (case cmpHnf (#hnf x, #hnf y) of
               GREATER => y :: insertSorted (x, ys)
             | _ => x :: y :: ys)
    in
      List.foldl insertSorted [] results
    end
end
