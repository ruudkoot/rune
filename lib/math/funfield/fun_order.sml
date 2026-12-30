(* Finite and infinite orders of algebraic function fields, maximal orders via
   Round-2 / Montes over `K[x]` and `K[1/x]`, integral bases, discriminants,
   fractional ideals in canonical `K[t]` row-HNF, prime ideal decomposition,
   differents, and `RingCtx.dedekind_ctx` adapters.

   Implements: FUN_ORDER *)

structure FunOrder :> FUN_ORDER =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField

  type 'a order = {
    field : 'a F.field,
    isInfinite : bool,
    isMaximal : bool,
    defPolyModel : 'a RatFunc.rfrac PolyCtx.poly,
    basisMat : 'a RatFunc.rfrac MatCtx.mat,
    basisMatInv : 'a RatFunc.rfrac MatCtx.mat,
    multTable : 'a PolyCtx.poly vector vector vector,
    traceGram : 'a PolyCtx.poly MatCtx.mat,
    discPoly : 'a PolyCtx.poly,
    indexPoly : 'a PolyCtx.poly
  }

  (* Canonical fractional ideal = (1 / den) * hnf in the order basis,
     with monic den in K[t], n x n row-HNF hnf over K[t], and gcd(den, hnf) = 1. *)
  type 'a ideal = {
    order : 'a order,
    hnf : 'a PolyCtx.poly MatCtx.mat,
    den : 'a PolyCtx.poly
  }

  type 'a prime_factor = {
    ideal : 'a ideal,
    basePoly : 'a PolyCtx.poly,
    ramIndex : int,
    inertiaDeg : int,
    uniformizer : 'a F.elt,
    antiUniformizer : 'a F.elt
  }

  (* ---- Coordinate conversions between F (in y over K(x)) and model power basis ---- *)

  fun modelDefPoly (fld : 'a F.field, isInf : bool) : 'a RatFunc.rfrac PolyCtx.poly =
    let val bCtx = F.baseCtx fld in
      Vector.map (C.rfracFromPoly bCtx)
        (if isInf then F.infiniteDefiningPoly fld else F.integralDefiningPoly fld)
    end

  fun xPowNeg (bCtx : 'a RingCtx.field_ctx, e : int) : 'a RatFunc.rfrac =
    let val r = #ring bCtx in
      if e = 0 then C.rfracOne bCtx
      else if e > 0 then RatFunc.make bCtx (C.polyPow r (C.xPoly bCtx, e), C.onePoly bCtx)
      else RatFunc.make bCtx (C.onePoly bCtx, C.polyPow r (C.xPoly bCtx, ~e))
    end

  (* Convert element in F (coords in 1, y, ..., y^(n-1) over K(x)) to model power basis
     (1, y_int, ..., y_int^(n-1) over K(x), or 1, y_oo, ..., y_oo^(n-1) over K(u)). *)
  fun eltToModelPow (ord : 'a order, a : 'a F.elt) : 'a RatFunc.rfrac vector =
    let
      val fld = #field ord
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val cs = F.toCoeffs (fld, a)
      val dScale = F.integralScale fld
      val n = F.degree fld
      val intPow =
        Vector.tabulate (n, fn i =>
          if i = 0 orelse PolyCtx.degree dScale = 0 then Vector.sub (cs, i)
          else
            let val dPow = RatFunc.make bCtx (C.onePoly bCtx, C.polyPow r (dScale, i)) in
              RatFunc.mul bCtx (Vector.sub (cs, i), dPow)
            end)
    in
      if not (#isInfinite ord) then intPow
      else
        let val k = F.infiniteScaleExp fld in
          Vector.tabulate (n, fn i =>
            let
              val rfU = C.rfracInvertVar bCtx (Vector.sub (intPow, i))
            in
              RatFunc.mul bCtx (rfU, xPowNeg (bCtx, ~(k * i)))
            end)
        end
    end

  (* Convert model power basis vector back to element in F. *)
  fun modelPowToElt (ord : 'a order, v : 'a RatFunc.rfrac vector) : 'a F.elt =
    let
      val fld = #field ord
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val n = F.degree fld
      val intPow =
        if not (#isInfinite ord) then v
        else
          let val k = F.infiniteScaleExp fld in
            Vector.tabulate (n, fn i =>
              let
                val rfX = C.rfracInvertVar bCtx (Vector.sub (v, i))
              in
                RatFunc.mul bCtx (rfX, xPowNeg (bCtx, ~(k * i)))
              end)
          end
      val dScale = F.integralScale fld
      val yPow =
        Vector.tabulate (n, fn i =>
          if i = 0 orelse PolyCtx.degree dScale = 0 then Vector.sub (intPow, i)
          else
            let val dPow = C.rfracFromPoly bCtx (C.polyPow r (dScale, i)) in
              RatFunc.mul bCtx (Vector.sub (intPow, i), dPow)
            end)
    in
      F.fromCoeffs (fld, yPow)
    end

  (* ---- Order construction ---- *)

  fun buildOrder (fld : 'a F.field, isInf : bool, isMax : bool, basisMat : 'a RatFunc.rfrac MatCtx.mat, idxPoly : 'a PolyCtx.poly)
        : 'a order =
    let
      val bCtx = F.baseCtx fld
      val defM = modelDefPoly (fld, isInf)
      val {basisMatInv, multTable, traceGram, discPoly} =
        C.computeOrderStructure (bCtx, defM, basisMat)
    in
      {field = fld,
       isInfinite = isInf,
       isMaximal = isMax,
       defPolyModel = defM,
       basisMat = basisMat,
       basisMatInv = basisMatInv,
       multTable = multTable,
       traceGram = traceGram,
       discPoly = discPoly,
       indexPoly = PolyCtx.makeMonic bCtx idxPoly}
    end

  fun equationOrder (fld : 'a F.field, isInf : bool) : 'a order =
    let
      val bCtx = F.baseCtx fld
      val ktR = #ring (RatFunc.fieldCtx bCtx)
      val n = F.degree fld
      val idMat = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then #one ktR else #zero ktR))
    in
      buildOrder (fld, isInf, false, idMat, C.onePoly bCtx)
    end

  fun equationOrderFinite (fld : 'a F.field) : 'a order = equationOrder (fld, false)

  fun equationOrderInfinite (fld : 'a F.field) : 'a order = equationOrder (fld, true)

  fun factorBaseOptOf (fld : 'a F.field) =
    if F.isGlobal fld then SOME (fn p => F.factorBasePoly (fld, p))
    else
      SOME (fn p => F.factorBasePoly (fld, p))

  fun maximalOrderFinite (fld : 'a F.field) : 'a order =
    if not (F.isSeparable fld) then
      MathError.raiseError (MathError.Unsupported, "FunOrder.maximalOrderFinite",
        "maximal order requires a separable extension over K(x)")
    else
      let
        val bCtx = F.baseCtx fld
        val defM = modelDefPoly (fld, false)
        val res = C.maximalOrderCore (F.budget fld, bCtx, F.finiteFieldOpt fld,
                    factorBaseOptOf fld, defM, false)
      in
        buildOrder (fld, false, true, #basisMat res, #indexPoly res)
      end

  fun maximalOrderInfinite (fld : 'a F.field) : 'a order =
    if not (F.isSeparable fld) then
      MathError.raiseError (MathError.Unsupported, "FunOrder.maximalOrderInfinite",
        "maximal order requires a separable extension over K(x)")
    else
      let
        val bCtx = F.baseCtx fld
        val defM = modelDefPoly (fld, true)
        val res = C.maximalOrderCore (F.budget fld, bCtx, F.finiteFieldOpt fld,
                    NONE, defM, true)
      in
        buildOrder (fld, true, true, #basisMat res, #indexPoly res)
      end

  fun pMaximalOrder (ord : 'a order, p0 : 'a PolyCtx.poly) : 'a order =
    let
      val fld = #field ord
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val p = PolyCtx.normalize r p0
    in
      if PolyCtx.degree p < 1 then
        MathError.raiseError (MathError.Domain, "FunOrder.pMaximalOrder",
          "prime polynomial must have degree >= 1")
      else if not (F.isSeparable fld) then
        MathError.raiseError (MathError.Unsupported, "FunOrder.pMaximalOrder",
          "p-maximal order requires a separable extension")
      else
        let
          val res = C.round2AtPrime (F.budget fld, bCtx, F.finiteFieldOpt fld,
                      #defPolyModel ord, #basisMat ord, p)
          val newIdx = PolyCtx.mul r (#indexPoly ord, #indexFactor res)
        in
          buildOrder (fld, #isInfinite ord, #isMaximal ord, #basisMat res, newIdx)
        end
    end

  (* ---- Order inspection & coordinates ---- *)

  fun field (ord : 'a order) = #field ord
  fun isInfinite (ord : 'a order) = #isInfinite ord
  fun isMaximal (ord : 'a order) = #isMaximal ord
  fun degree (ord : 'a order) = F.degree (#field ord)
  fun basisMatrix (ord : 'a order) = #basisMat ord
  fun basisMatrixInv (ord : 'a order) = #basisMatInv ord
  fun discriminant (ord : 'a order) = #discPoly ord
  fun index (ord : 'a order) = #indexPoly ord

  fun basis (ord : 'a order) : 'a F.elt vector =
    Vector.map (fn row => modelPowToElt (ord, row)) (#basisMat ord)

  fun toOrderCoords (ord : 'a order, a : 'a F.elt) : 'a RatFunc.rfrac vector =
    let
      val ktR = #ring (RatFunc.fieldCtx (F.baseCtx (#field ord)))
      val powV = eltToModelPow (ord, a)
    in
      C.vecMatMul ktR (powV, #basisMatInv ord)
    end

  fun fromOrderCoords (ord : 'a order, cs : 'a RatFunc.rfrac vector) : 'a F.elt =
    let
      val n = degree ord
    in
      if Vector.length cs <> n then
        MathError.raiseError (MathError.DimensionMismatch, "FunOrder.fromOrderCoords",
          "coordinate vector length differs from order degree")
      else
        let
          val ktR = #ring (RatFunc.fieldCtx (F.baseCtx (#field ord)))
          val powV = C.vecMatMul ktR (cs, #basisMat ord)
        in
          modelPowToElt (ord, powV)
        end
    end

  fun isIntegral (ord : 'a order, a : 'a F.elt) : bool =
    let
      val bCtx = F.baseCtx (#field ord)
      val coords = toOrderCoords (ord, a)
    in
      if not (#isInfinite ord) then
        Vector.all (fn rf => C.rfracIsZero rf orelse PolyCtx.degree (RatFunc.denominator rf) = 0) coords
      else
        (* Infinite order is localized at u = 0: check u does not divide denominator of any coord *)
        let val uPoly = C.xPoly bCtx in
          Vector.all (fn rf =>
            C.rfracIsZero rf orelse C.polyValAt bCtx (RatFunc.denominator rf, uPoly) = 0) coords
        end
    end

  (* ---- Fractional ideals in canonical K[t] row-HNF ---- *)

  fun normalizeIdeal (ord : 'a order, rawMat : 'a PolyCtx.poly MatCtx.mat, rawDen0 : 'a PolyCtx.poly) : 'a ideal =
    let
      val bCtx = F.baseCtx (#field ord)
      val r = #ring bCtx
      val polyEuc = PolyCtx.polyEuclideanCtx bCtx
      val n = degree ord
      val rawDen = PolyCtx.normalize r rawDen0
    in
      if C.polyIsZero rawDen then
        MathError.raiseError (MathError.DivByZero, "FunOrder.ideal", "ideal denominator is zero")
      else
        let
          val {h = hFull, ...} = MatCtx.hnfEuclidean polyEuc rawMat
          val hN = Vector.tabulate (n, fn i => Vector.sub (hFull, i))
          (* Check full rank: every diagonal entry must be nonzero *)
          fun checkRank i =
            if i >= n then ()
            else if C.polyIsZero (Vector.sub (Vector.sub (hN, i), i)) then
              MathError.raiseError (MathError.Domain, "FunOrder.ideal",
                "fractional ideal must be nonzero (full rank)")
            else checkRank (i + 1)
          val () = checkRank 0
          val denMonic = PolyCtx.makeMonic bCtx rawDen
          val allEntries =
            Vector.foldl (fn (row, acc0) => Vector.foldl (op ::) acc0 row) [denMonic] hN
          val g = C.polyGcdList bCtx allEntries
          val (hCanon, dCanon) =
            if PolyCtx.degree g <= 0 then (hN, denMonic)
            else
              let
                val hDiv = Vector.map (Vector.map (fn entry =>
                  if C.polyIsZero entry then entry
                  else C.polyExactDiv bCtx ("FunOrder.normalizeIdeal", entry, g))) hN
                val dDiv = C.polyExactDiv bCtx ("FunOrder.normalizeIdeal", denMonic, g)
              in
                (hDiv, PolyCtx.makeMonic bCtx dDiv)
              end
        in
          {order = ord, hnf = hCanon, den = dCanon}
        end
    end

  fun idealOrder (idl : 'a ideal) = #order idl
  fun idealHnf (idl : 'a ideal) = #hnf idl
  fun idealDenom (idl : 'a ideal) = #den idl

  fun oneIdeal (ord : 'a order) : 'a ideal =
    let
      val bCtx = F.baseCtx (#field ord)
      val n = degree ord
      val idH = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then C.onePoly bCtx else C.emptyPoly ()))
    in
      {order = ord, hnf = idH, den = C.onePoly bCtx}
    end

  fun idealFromHnf (ord : 'a order, h : 'a PolyCtx.poly MatCtx.mat, den : 'a PolyCtx.poly) : 'a ideal =
    let
      val n = degree ord
    in
      if Vector.length h < n then
        MathError.raiseError (MathError.DimensionMismatch, "FunOrder.idealFromHnf",
          "HNF matrix has fewer than degree rows")
      else
        normalizeIdeal (ord, h, den)
    end

  fun idealFromRFMat (ord : 'a order, m : 'a RatFunc.rfrac MatCtx.mat) : 'a ideal =
    let
      val bCtx = F.baseCtx (#field ord)
      val (den, polyM) = C.clearMatDenom bCtx m
    in
      normalizeIdeal (ord, polyM, den)
    end

  fun idealBasis (idl : 'a ideal) : 'a F.elt vector =
    let
      val ord = #order idl
      val bCtx = F.baseCtx (#field ord)
      val d = #den idl
    in
      Vector.map (fn row =>
        fromOrderCoords (ord, Vector.map (fn entry => RatFunc.make bCtx (entry, d)) row)) (#hnf idl)
    end

  fun idealFromGens (ord : 'a order, gens : 'a F.elt list) : 'a ideal =
    let
      val fld = #field ord
      val nzGens = List.filter (fn g => not (F.isZero (fld, g))) gens
    in
      case nzGens of
        [] => MathError.raiseError (MathError.Domain, "FunOrder.idealFromGens",
          "fractional ideal requires at least one nonzero generator")
      | _ =>
          let
            val wBasis = basis ord
            val n = degree ord
            val rows =
              List.concat (List.map (fn g =>
                List.tabulate (n, fn i => toOrderCoords (ord, F.mul (fld, g, Vector.sub (wBasis, i))))) nzGens)
          in
            idealFromRFMat (ord, Vector.fromList rows)
          end
    end

  fun principalIdeal (ord : 'a order, a : 'a F.elt) : 'a ideal =
    idealFromGens (ord, [a])

  fun sameOrder (o1 : 'a order, o2 : 'a order) : bool =
    #isInfinite o1 = #isInfinite o2 andalso degree o1 = degree o2

  fun idealEqual (i1 : 'a ideal, i2 : 'a ideal) : bool =
    if not (sameOrder (#order i1, #order i2)) then false
    else
      let
        val r = #ring (F.baseCtx (#field (#order i1)))
        val n = degree (#order i1)
      in
        C.polyEqual r (#den i1, #den i2) andalso
        let
          fun loopI i =
            if i >= n then true
            else
              let
                val r1 = Vector.sub (#hnf i1, i)
                val r2 = Vector.sub (#hnf i2, i)
                fun loopJ j =
                  if j >= n then loopI (i + 1)
                  else C.polyEqual r (Vector.sub (r1, j), Vector.sub (r2, j)) andalso loopJ (j + 1)
              in
                loopJ 0
              end
        in
          loopI 0
        end
      end

  fun idealCompare (i1 : 'a ideal, i2 : 'a ideal) : General.order =
    let
      val r = #ring (F.baseCtx (#field (#order i1)))
      val n = degree (#order i1)
    in
      case C.polyCompare r (#den i1, #den i2) of
        EQUAL =>
          let
            fun loopI i =
              if i >= n then EQUAL
              else
                let
                  val r1 = Vector.sub (#hnf i1, i)
                  val r2 = Vector.sub (#hnf i2, i)
                  fun loopJ j =
                    if j >= n then loopI (i + 1)
                    else
                      case C.polyCompare r (Vector.sub (r1, j), Vector.sub (r2, j)) of
                        EQUAL => loopJ (j + 1)
                      | ord => ord
                in
                  loopJ 0
                end
          in
            loopI 0
          end
      | ord => ord
    end

  fun idealIsIntegral (idl : 'a ideal) : bool =
    PolyCtx.degree (#den idl) = 0

  fun idealRFMat (idl : 'a ideal) : 'a RatFunc.rfrac MatCtx.mat =
    let
      val bCtx = F.baseCtx (#field (#order idl))
      val d = #den idl
    in
      Vector.map (Vector.map (fn p => RatFunc.make bCtx (p, d))) (#hnf idl)
    end

  fun idealContains (idl : 'a ideal, a : 'a F.elt) : bool =
    let
      val ord = #order idl
      val fld = #field ord
      val bCtx = F.baseCtx fld
      val ktCtx = RatFunc.fieldCtx bCtx
      val ktR = #ring ktCtx
      val aCoords = toOrderCoords (ord, a)
      val mRF = idealRFMat idl
    in
      case MatCtx.invOpt ktCtx mRF of
        NONE => false
      | SOME mInv =>
          let val relCoords = C.vecMatMul ktR (aCoords, mInv) in
            if not (#isInfinite ord) then
              Vector.all (fn rf => C.rfracIsZero rf orelse PolyCtx.degree (RatFunc.denominator rf) = 0) relCoords
            else
              let val uPoly = C.xPoly bCtx in
                Vector.all (fn rf => C.rfracIsZero rf orelse C.polyValAt bCtx (RatFunc.denominator rf, uPoly) = 0) relCoords
              end
          end
    end

  fun idealSubset (i1 : 'a ideal, i2 : 'a ideal) : bool =
    Vector.all (fn b => idealContains (i2, b)) (idealBasis i1)

  fun idealAdd (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    let
      val ord = #order i1
      val bCtx = F.baseCtx (#field ord)
      val r = #ring bCtx
      val d1 = #den i1
      val d2 = #den i2
      val l = PolyCtx.lcm bCtx (d1, d2)
      val s1 = C.polyExactDiv bCtx ("FunOrder.idealAdd", l, d1)
      val s2 = C.polyExactDiv bCtx ("FunOrder.idealAdd", l, d2)
      val n = degree ord
      val rows =
        Vector.tabulate (2 * n, fn i =>
          if i < n then Vector.map (fn p => PolyCtx.mul r (p, s1)) (Vector.sub (#hnf i1, i))
          else Vector.map (fn p => PolyCtx.mul r (p, s2)) (Vector.sub (#hnf i2, i - n)))
    in
      normalizeIdeal (ord, rows, l)
    end

  fun idealMul (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    let
      val ord = #order i1
      val bCtx = F.baseCtx (#field ord)
      val r = #ring bCtx
      val n = degree ord
      val multTab = #multTable ord
      val h1 = #hnf i1
      val h2 = #hnf i2
      val prodRows =
        Vector.tabulate (n * n, fn idx =>
          let
            val rowA = Vector.sub (h1, idx div n)
            val rowB = Vector.sub (h2, idx mod n)
            val out = Array.array (n, C.emptyPoly ())
            fun loopI i =
              if i >= n then ()
              else
                let val ai = Vector.sub (rowA, i) in
                  if C.polyIsZero ai then loopI (i + 1)
                  else
                    let
                      val mI = Vector.sub (multTab, i)
                      fun loopJ j =
                        if j >= n then ()
                        else
                          let val bj = Vector.sub (rowB, j) in
                            if C.polyIsZero bj then loopJ (j + 1)
                            else
                              let
                                val ab = PolyCtx.mul r (ai, bj)
                                val cVec = Vector.sub (mI, j)
                                fun loopK k =
                                  if k >= n then ()
                                  else
                                    let val ck = Vector.sub (cVec, k) in
                                      if C.polyIsZero ck then loopK (k + 1)
                                      else
                                        (Array.update (out, k, PolyCtx.add r (Array.sub (out, k), PolyCtx.mul r (ab, ck)));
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
          end)
      val newDen = PolyCtx.mul r (#den i1, #den i2)
    in
      normalizeIdeal (ord, prodRows, newDen)
    end

  fun idealColon (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    let
      val ord = #order i1
      val bCtx = F.baseCtx (#field ord)
      val r = #ring bCtx
      val ktCtx = RatFunc.fieldCtx bCtx
      val ktR = #ring ktCtx
      val polyEuc = PolyCtx.polyEuclideanCtx bCtx
      val n = degree ord
      val h1RF = idealRFMat i1
      val h1Inv =
        case MatCtx.invOpt ktCtx h1RF of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "FunOrder.idealColon", "ideal matrix is singular")
      val h2 = #hnf i2
      val d2 = #den i2
      val multTab = #multTable ord
      (* Build n x n^2 matrix A over K(t): for each basis element w_i (row i) and each basis beta_j of i2,
         entry (i, j*n + k) is coordinate k of (w_i * beta_j) in basis of i1. *)
      val aMat =
        Vector.tabulate (n, fn i =>
          let
            val mI = Vector.sub (multTab, i)
            val rowArr = Array.array (n * n, #zero ktR)
            fun loopJ j =
              if j >= n then ()
              else
                let
                  val betaJ = Vector.sub (h2, j)
                  val prodO =
                    Vector.tabulate (n, fn k =>
                      let
                        fun sumL (l, acc) =
                          if l >= n then acc
                          else
                            let val bl = Vector.sub (betaJ, l) in
                              if C.polyIsZero bl then sumL (l + 1, acc)
                              else sumL (l + 1,
                                PolyCtx.add r (acc, PolyCtx.mul r (bl, Vector.sub (Vector.sub (mI, l), k))))
                            end
                      in
                        RatFunc.make bCtx (sumL (0, C.emptyPoly ()), d2)
                      end)
                  val inI1 = C.vecMatMul ktR (prodO, h1Inv)
                  fun copyK k =
                    if k >= n then ()
                    else (Array.update (rowArr, j * n + k, Vector.sub (inI1, k)); copyK (k + 1))
                in
                  copyK 0;
                  loopJ (j + 1)
                end
            val () = loopJ 0
          in
            Array.vector rowArr
          end)
      val (bigD, aPoly) = C.clearMatDenom bCtx aMat
      val aTrans = MatCtx.transpose aPoly
      val {h = hFull, ...} = MatCtx.hnfEuclidean polyEuc aTrans
      val hSquare = Vector.tabulate (n, fn i => Vector.sub (hFull, i))
      val hSquareTransRF =
        MatCtx.transpose (Vector.map (Vector.map (C.rfracFromPoly bCtx)) hSquare)
      val hInv =
        case MatCtx.invOpt ktCtx hSquareTransRF of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "FunOrder.idealColon",
            "colon ideal transpose HNF is singular")
      val bigDRF = C.rfracFromPoly bCtx bigD
      val resRF = Vector.map (Vector.map (fn c => RatFunc.mul bCtx (bigDRF, c))) hInv
    in
      idealFromRFMat (ord, resRF)
    end

  fun idealInv (idl : 'a ideal) : 'a ideal =
    idealColon (oneIdeal (#order idl), idl)

  fun idealDiv (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    idealMul (i1, idealInv i2)

  fun idealIntersect (i1 : 'a ideal, i2 : 'a ideal) : 'a ideal =
    idealInv (idealAdd (idealInv i1, idealInv i2))

  fun idealPow (idl : 'a ideal, e : int) : 'a ideal =
    let
      val ord = #order idl
      fun powPos (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then idealMul (acc, base) else acc in
            if k = 1 then acc' else powPos (idealMul (base, base), k div 2, acc')
          end
    in
      if e = 0 then oneIdeal ord
      else if e < 0 then powPos (idealInv idl, ~e, oneIdeal ord)
      else powPos (idl, e, oneIdeal ord)
    end

  fun idealNorm (idl : 'a ideal) : 'a RatFunc.rfrac =
    let
      val ord = #order idl
      val bCtx = F.baseCtx (#field ord)
      val r = #ring bCtx
      val n = degree ord
      (* Determinant of upper-triangular HNF is product of diagonal entries *)
      fun prodDiag (i, acc) =
        if i >= n then acc
        else prodDiag (i + 1, PolyCtx.mul r (acc, Vector.sub (Vector.sub (#hnf idl, i), i)))
      val num = prodDiag (0, C.onePoly bCtx)
      val den = C.polyPow r (#den idl, n)
    in
      RatFunc.make bCtx (num, den)
    end

  (* ---- Codifferent and Different ideals ---- *)

  fun codifferent (ord : 'a order) : 'a ideal =
    let
      val bCtx = F.baseCtx (#field ord)
      val ktCtx = RatFunc.fieldCtx bCtx
      val tRF = Vector.map (Vector.map (C.rfracFromPoly bCtx)) (#traceGram ord)
    in
      case MatCtx.invOpt ktCtx tRF of
        NONE => MathError.raiseError (MathError.Singular, "FunOrder.codifferent",
          "trace matrix is singular (inseparable extension)")
      | SOME tInv => idealFromRFMat (ord, tInv)
    end

  fun different (ord : 'a order) : 'a ideal =
    idealInv (codifferent ord)

  (* ---- Prime decomposition, ideal factorization, and valuations ---- *)

  fun decomposePrime (ord : 'a order, p0 : 'a PolyCtx.poly) : 'a prime_factor list =
    let
      val fld = #field ord
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
      val p = PolyCtx.normalize r p0
    in
      if not (#isMaximal ord) then
        MathError.raiseError (MathError.Unsupported, "FunOrder.decomposePrime",
          "prime decomposition requires a maximal order")
      else if PolyCtx.degree p < 1 then
        MathError.raiseError (MathError.Domain, "FunOrder.decomposePrime",
          "prime polynomial must have degree >= 1")
      else
        let
          val raw = C.decomposePrimeCore
            (bCtx, F.finiteFieldOpt fld, fn (mp, g) => F.factorExtPoly (fld, mp, g),
             #defPolyModel ord, #basisMat ord, #basisMatInv ord,
             #multTable ord, #traceGram ord, p)
        in
          List.map (fn item =>
            {ideal = {order = ord, hnf = #hnf item, den = C.onePoly bCtx},
             basePoly = #basePoly item,
             ramIndex = #ramIndex item,
             inertiaDeg = #inertiaDeg item,
             uniformizer = modelPowToElt (ord, #uniformizerPow item),
             antiUniformizer = modelPowToElt (ord, #antiUniformizerPow item)}) raw
        end
    end

  fun valuationAtPrime (pf : 'a prime_factor, a : 'a F.elt) : int =
    let
      val ord = #order (#ideal pf)
      val fld = #field ord
      val bCtx = F.baseCtx fld
    in
      if F.isZero (fld, a) then
        MathError.raiseError (MathError.DivByZero, "FunOrder.valuationAtPrime",
          "valuation of zero element is undefined")
      else
        let
          val coords = toOrderCoords (ord, a)
          val (den, _) = C.clearVecDenom bCtx coords
          val p = #basePoly pf
          val (vDenP, _) = C.polySplitAt bCtx (den, p)
          (* Multiply a by den(t) in model coordinates so it is strictly integral in K[t]-order *)
          val denElt =
            let
              val denPow = Vector.tabulate (degree ord, fn i =>
                if i = 0 then C.rfracFromPoly bCtx den else C.rfracZero bCtx)
            in
              modelPowToElt (ord, denPow)
            end
          val aInt = F.mul (fld, a, denElt)
          val tau = #antiUniformizer pf
          fun isStrictOrderIntegral (x : 'a F.elt) : bool =
            let val cs = toOrderCoords (ord, x) in
              Vector.all (fn rf => C.rfracIsZero rf orelse PolyCtx.degree (RatFunc.denominator rf) = 0) cs
            end
          fun countInt (cur, acc) =
            let val next = F.mul (fld, cur, tau) in
              if isStrictOrderIntegral next then countInt (next, acc + 1) else acc
            end
          val vInt = countInt (aInt, 0)
        in
          vInt - vDenP * (#ramIndex pf)
        end
    end

  fun idealValuationAtPrime (pf : 'a prime_factor, idl : 'a ideal) : int =
    let
      val basisElts = idealBasis idl
      val fld = #field (#order idl)
      val n = Vector.length basisElts
      fun loop (i, minOpt) =
        if i >= n then
          (case minOpt of
             SOME v => v
           | NONE => MathError.raiseError (MathError.Domain, "FunOrder.idealValuationAtPrime", "zero ideal"))
        else
          let val bi = Vector.sub (basisElts, i) in
            if F.isZero (fld, bi) then loop (i + 1, minOpt)
            else
              let val v = valuationAtPrime (pf, bi) in
                case minOpt of
                  NONE => loop (i + 1, SOME v)
                | SOME cur => loop (i + 1, SOME (Int.min (cur, v)))
              end
          end
    in
      loop (0, NONE)
    end

  fun idealFactor (idl : 'a ideal) : ('a prime_factor * int) list =
    let
      val ord = #order idl
      val fld = #field ord
      val bCtx = F.baseCtx fld
      val r = #ring bCtx
    in
      if not (#isMaximal ord) then
        MathError.raiseError (MathError.Unsupported, "FunOrder.idealFactor",
          "ideal factorization requires a maximal order")
      else if #isInfinite ord then
        let
          val primes = decomposePrime (ord, C.xPoly bCtx)
        in
          List.mapPartial (fn pf =>
            let val v = idealValuationAtPrime (pf, idl) in
              if v = 0 then NONE else SOME (pf, v)
            end) primes
        end
      else
        let
          val n = degree ord
          fun prodDiag (i, acc) =
            if i >= n then acc
            else prodDiag (i + 1, PolyCtx.mul r (acc, Vector.sub (Vector.sub (#hnf idl, i), i)))
          val detH = prodDiag (0, C.onePoly bCtx)
          val prodP = PolyCtx.mul r (detH, #den idl)
        in
          if PolyCtx.degree prodP <= 0 then []
          else
            let
              val (_, facs) = F.factorBasePoly (fld, prodP)
              fun addDistinct (p, acc) =
                if List.exists (fn q => C.polyEqual r (p, q)) acc then acc else p :: acc
              val basePrimes = List.rev (List.foldl (fn ((p, _), acc) => addDistinct (p, acc)) [] facs)
              fun collectPrime p =
                List.mapPartial (fn pf =>
                  let val v = idealValuationAtPrime (pf, idl) in
                    if v = 0 then NONE else SOME (pf, v)
                  end) (decomposePrime (ord, p))
            in
              List.concat (List.map collectPrime basePrimes)
            end
        end
    end

  (* ---- RingCtx.dedekind_ctx adapter ---- *)

  fun dedekindCtx (ord : 'a order) : ('a F.elt, 'a ideal) RingCtx.dedekind_ctx =
    let
      val fld = #field ord
      val fCtx = F.fieldCtx fld
      val fRing = #ring fCtx
      val bCtx = F.baseCtx fld
      val orderRing : 'a F.elt RingCtx.ring_ctx = {
        name = (if #isInfinite ord then "O_oo(" else "O_fin(") ^ #name fRing ^ ")",
        isCommutative = true,
        characteristic = #characteristic fRing,
        zero = F.zero fld,
        one = F.one fld,
        isZero = fn a => F.isZero (fld, a),
        equal = fn (a, b) => F.equal (fld, a, b),
        compare = fn (a, b) => F.compare (fld, a, b),
        toString = fn a => F.toString (fld, a),
        add = fn (a, b) => F.add (fld, a, b),
        sub = fn (a, b) => F.sub (fld, a, b),
        neg = fn a => F.neg (fld, a),
        mul = fn (a, b) => F.mul (fld, a, b),
        fromInt = #fromInt fRing,
        invOpt = fn a =>
          if F.isZero (fld, a) then NONE
          else
            let val invA = F.inv (fld, a) in
              if isIntegral (ord, invA) then SOME invA else NONE
            end
      }
      val domain : 'a F.elt RingCtx.integral_domain_ctx = {
        ring = orderRing,
        exactDiv = fn (a, b) =>
          if F.isZero (fld, b) then NONE
          else
            let val q = F.divF (fld, a, b) in
              if isIntegral (ord, q) then SOME q else NONE
            end,
        unitNormal = fn a => {unitPart = F.one fld, canonical = a}
      }
      fun tryPrincipal (idl : 'a ideal) : 'a F.elt option =
        if idealEqual (idl, oneIdeal ord) then SOME (F.one fld)
        else if #isInfinite ord andalso #isMaximal ord then
          (* Semilocal PID at infinity: every fractional ideal is principal *)
          let
            val facs = idealFactor idl
            val gen =
              List.foldl (fn ((pf, e), acc) =>
                F.mul (fld, acc, F.pow (fld, #uniformizer pf, IntInf.fromInt e))) (F.one fld) facs
          in
            SOME gen
          end
        else
          (* Check whether any basis element generates idl *)
          let
            val bElts = idealBasis idl
            val n = Vector.length bElts
            fun search i =
              if i >= n then NONE
              else
                let val bi = Vector.sub (bElts, i) in
                  if not (F.isZero (fld, bi)) andalso idealEqual (principalIdeal (ord, bi), idl) then
                    SOME bi
                  else search (i + 1)
                end
            val _ = bCtx
          in
            search 0
          end
    in
      {domain = domain,
       idealFromGens = fn gens => idealFromGens (ord, gens),
       idealAdd = idealAdd,
       idealMul = idealMul,
       idealFactor = fn idl => List.map (fn (pf, e) => (#ideal pf, e)) (idealFactor idl),
       isPrincipal = tryPrincipal}
    end
end
