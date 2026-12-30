(* Pizer-Kohel Brandt modules over definite quaternion Eichler orders:
   weight-2 and higher even-weight Brandt/Hecke matrices, Eichler trace
   formula, theta series, monodromy pairing, and Hecke eigenform decomposition.

   Implements: BRANDT_MOD *)

structure BrandtMod :> BRANDT_MOD =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val r0 = Rational.zero
  val r1 = Rational.one
  val r2 = Rational.fromInt 2

  type eigen_qexp = {
    fieldPoly : RatPoly.t,
    coeffs : RatPoly.t vector
  }

  (* ---- Quadratic field Q(sqrt(a)) helpers for higher-weight Galois descent ---- *)

  type quad_elt = Rational.t * Rational.t (* c0 + c1*sqrt(a) *)

  fun qAdd ((x0, x1) : quad_elt, (y0, y1) : quad_elt) : quad_elt =
    (Rational.+ (x0, y0), Rational.+ (x1, y1))

  fun qSub ((x0, x1) : quad_elt, (y0, y1) : quad_elt) : quad_elt =
    (Rational.- (x0, y0), Rational.- (x1, y1))

  fun qMul (a : Rational.t) ((x0, x1) : quad_elt, (y0, y1) : quad_elt) : quad_elt =
    (Rational.+ (Rational.* (x0, y0), Rational.* (a, Rational.* (x1, y1))),
     Rational.+ (Rational.* (x0, y1), Rational.* (x1, y0)))

  val qZero : quad_elt = (r0, r0)
  val qOne : quad_elt = (r1, r0)

  (* Multiply polynomial p over Q(sqrt(a)) by linear factor (alpha*X + beta*Y) -> ascending deg *)
  fun mulLinQuad (a : Rational.t, p : quad_elt vector, alpha : quad_elt, beta : quad_elt) : quad_elt vector =
    let
      val n = Vector.length p
      val add = qAdd
      val mul = qMul a
    in
      Vector.tabulate (n + 1, fn i =>
        let
          val t1 = if i < n then mul (beta, Vector.sub (p, i)) else qZero
          val t2 = if i > 0 then mul (alpha, Vector.sub (p, i - 1)) else qZero
        in
          add (t1, t2)
        end)
    end

  (* Sym^d representation of quaternion element x in (a, b)_Q descended to Q^{d+1} for even d = 2r >= 2!
     Embedding iota(x0 + x1*i + x2*j + x3*k) = [x0 + x1*sqrt(a), x2 + x3*sqrt(a); b*(x2 - x3*sqrt(a)), x0 - x1*sqrt(a)].
     Action: (g . P)(X, Y) = P((X, Y) * g) on basis e_t = X^{d-t} Y^t (0 <= t <= d).
     Galois descent basis P of W_d(Q) = {v : sigma(v) = b^{-r} * rho_d(iota(j)) * v}:
       for t = 0..r-1: v_t^+ = e_t + b^{r-t} * e_{d-t}
       for t = r:      v_r^+ = e_r
       for t = 0..r-1: v_t^- = sqrt(a) * (e_t - b^{r-t} * e_{d-t})! *)
  fun symRepRational (alg : QuatAlg.quat_q, d : int, x : QuatAlg.elt_q) : RatMat.t =
    let
      val (a, b) = QuatAlg.paramsQ alg
      val (x0, x1, x2, x3) = QuatAlg.toCoordsQ x
      val dimV = d + 1
      val r = d div 2
      val m00 : quad_elt = (x0, x1)
      val m01 : quad_elt = (x2, x3)
      val m10 : quad_elt = (Rational.* (b, x2), Rational.~ (Rational.* (b, x3)))
      val m11 : quad_elt = (x0, Rational.~ x1)
      (* X' = m00*X + m10*Y, Y' = m01*X + m11*Y; poly coeff at index k is coeff of X^{deg-k} Y^k *)
      fun powLin (alpha, beta, maxDeg) : quad_elt vector vector =
        let
          fun build (k, prev, acc) =
            if k > maxDeg then Vector.fromList (List.rev acc)
            else
              let val cur = mulLinQuad (a, prev, beta, alpha) in
                build (k + 1, cur, cur :: acc)
              end
          val p0 = Vector.fromList [qOne]
        in
          build (1, p0, [p0])
        end
      val powX = powLin (m00, m10, d)
      val powY = powLin (m01, m11, d)
      val mul = qMul a
      (* Compute column t of M_K: image of e_t = X^{d-t} Y^t *)
      fun polyMulQuad (p1 : quad_elt vector, p2 : quad_elt vector) : quad_elt vector =
        let
          val n1 = Vector.length p1
          val n2 = Vector.length p2
          val outLen = n1 + n2 - 1
        in
          Vector.tabulate (outLen, fn k =>
            let
              val lo = Int.max (0, k - (n2 - 1))
              val hi = Int.min (n1 - 1, k)
              fun sumLoop (i, acc) =
                if i > hi then acc
                else sumLoop (i + 1, qAdd (acc, mul (Vector.sub (p1, i), Vector.sub (p2, k - i))))
            in
              sumLoop (lo, qZero)
            end)
        end
      val colsK : quad_elt vector vector =
        Vector.tabulate (dimV, fn t => polyMulQuad (Vector.sub (powX, d - t), Vector.sub (powY, t)))
      val bPows = Vector.tabulate (r + 1, fn k => if k = 0 then r1 else Rational.pow (b, k))
      val invTwo = Rational.make (i1, i2)
      val invTwoA = Rational.inv (Rational.* (r2, a))
      (* Apply M_K to basis vector j of P, then apply P^{-1} and extract rational part!
         Basis j of P:
           0 <= j < r:     e_j + b^{r-j} * e_{d-j}
           j = r:          e_r
           r < j <= d:     let t = j - r - 1 (0 <= t < r): sqrt(a) * (e_t - b^{r-t} * e_{d-t})
         Inverse P^{-1} on vector w = (w_0, ..., w_d) in K^{d+1}:
           row 0 <= i < r:     (1/2) * (w_i + b^{-(r-i)} * w_{d-i})   [must be rational!]
           row i = r:          w_r                                    [must be rational!]
           row r < i <= d:     let t = i - r - 1: (1/(2*sqrt(a))) * (w_t - b^{-(r-t)} * w_{d-t})
                               = (1/(2*a)) * sqrt(a)-coeff of (w_t - b^{-(r-t)} * w_{d-t})! *)
      val bInvPows = Vector.tabulate (r + 1, fn k => Rational.inv (Vector.sub (bPows, k)))
      fun imgBasisCol (j : int) : quad_elt vector =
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
                (Rational.+ (u0, Rational.* (brj, v0)), Rational.+ (u1, Rational.* (brj, v1)))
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
                val d0 = Rational.- (u0, Rational.* (brt, v0))
                val d1 = Rational.- (u1, Rational.* (brt, v1))
              in
                (* Multiply (d0 + d1*sqrt(a)) by sqrt(a) -> (a*d1, d0) *)
                (Rational.* (a, d1), d0)
              end)
          end
      val imgCols = Vector.tabulate (dimV, imgBasisCol)
    in
      RatMat.fromRows (Vector.tabulate (dimV, fn i =>
        Vector.tabulate (dimV, fn j =>
          let val w = Vector.sub (imgCols, j) in
            if i < r then
              let
                val (a0, _) = Vector.sub (w, i)
                val (b0, _) = Vector.sub (w, d - i)
                val invB = Vector.sub (bInvPows, r - i)
              in
                Rational.* (invTwo, Rational.+ (a0, Rational.* (invB, b0)))
              end
            else if i = r then
              #1 (Vector.sub (w, r))
            else
              let
                val t = i - r - 1
                val (_, a1) = Vector.sub (w, t)
                val (_, b1) = Vector.sub (w, d - t)
                val invB = Vector.sub (bInvPows, r - t)
              in
                (* (1/(2*sqrt(a))) * (w_t - b^{-(r-t)} * w_{d-t}) has real part = (1/2)*(a1 - invB*b1)! *)
                Rational.* (invTwo, Rational.- (a1, Rational.* (invB, b1)))
              end
          end)))
    end

  (* ---- Internal representation ---- *)

  type block_info = {
    invColBasis : RatMat.t, (* (d+1) x d_j column basis of W_d^{O_j^*} *)
    dimBlock : int,
    offset : int
  }

  type t_rec = {
    disc : IntInf.int,
    lev : IntInf.int,
    wt : int,
    ord : QuatAlg.order_q,
    alg : QuatAlg.quat_q,
    classes : QuatAlg.ideal_q vector,
    rightOrders : QuatAlg.order_q vector,
    unitOrders : int vector,  (* e_j = |O_R(I_j)^*| *)
    weights : int vector,     (* w_j = e_j div 2 *)
    massVal : Rational.t,
    (* Connecting ideals M_{i,j} = I_i^{-1} I_j = idealColonRightQ (I_j, I_i) *)
    connIdeals : QuatAlg.ideal_q vector vector,
    connNorms : Rational.t vector vector,
    (* For higher even weight k >= 4: invariant blocks *)
    blocks : block_info vector,
    totalDim : int
  }

  type t = t_rec

  type subspace = {
    disc : IntInf.int,
    lev : IntInf.int,
    wt : int,
    ambientDim : int,
    basis : RatMat.t (* r x ambientDim row basis *)
  }

  (* ---- Constructors ---- *)

  fun fromOrder (ord : QuatAlg.order_q, weight : int) : t =
    let
      val alg = QuatAlg.orderAlgQ ord
      val () =
        if not (QuatAlg.isDefiniteQ alg) then
          MathError.raiseError (MathError.Domain, "BrandtMod.fromOrder",
            "Brandt module requires a definite quaternion order")
        else if not (QuatAlg.isEichlerOrderQ ord) then
          MathError.raiseError (MathError.Domain, "BrandtMod.fromOrder",
            "Brandt module requires an Eichler order")
        else if weight < 2 orelse weight mod 2 <> 0 then
          MathError.raiseError (MathError.Domain, "BrandtMod.fromOrder",
            "weight must be an even integer >= 2")
        else ()
      val d = QuatAlg.discriminantQ alg
      val n = QuatAlg.orderLevelQ ord
      val classList = QuatAlg.leftIdealClassesQ ord
      val classes = Vector.fromList classList
      val h = Vector.length classes
      val rightOrders = Vector.tabulate (h, fn j => QuatAlg.rightOrderQ (Vector.sub (classes, j)))
      val unitOrders = Vector.tabulate (h, fn j => QuatAlg.unitGroupOrderQ (Vector.sub (rightOrders, j)))
      val weights = Vector.map (fn e => e div 2) unitOrders
      val massVal = Rational./ (QuatAlg.eichlerMassQ ord, r2)
      (* Precompute connecting ideals M_{i,j} = I_i^{-1} I_j *)
      val connIdeals = Vector.tabulate (h, fn i =>
        Vector.tabulate (h, fn j =>
          if i = j then QuatAlg.idealFromOrderQ (Vector.sub (rightOrders, i))
          else QuatAlg.idealColonRightQ (Vector.sub (classes, j), Vector.sub (classes, i))))
      val connNorms = Vector.tabulate (h, fn i =>
        Vector.tabulate (h, fn j => QuatAlg.idealNormQ (Vector.sub (Vector.sub (connIdeals, i), j))))
      val (blocks, totalDim) =
        if weight = 2 then
          (Vector.fromList [], h)
        else
          let
            val deg = weight - 2
            val dimV = deg + 1
            fun buildBlocks (j, off, acc) =
              if j >= h then (Vector.fromList (List.rev acc), off)
              else
                let
                  val units = QuatAlg.unitGroupQ (Vector.sub (rightOrders, j))
                  val eJ = List.length units
                  val zeroM = RatMat.fromRows (Vector.tabulate (dimV, fn _ => Vector.tabulate (dimV, fn _ => r0)))
                  val sumM = List.foldl (fn (u, accM) =>
                    RatMat.add (accM, symRepRational (alg, deg, u))) zeroM units
                  val proj = RatMat.scale (Rational.make (i1, IntInf.fromInt eJ), sumM)
                  val colB = RatMat.colSpace proj
                  val dJ = RatMat.cols colB
                  val blk : block_info = {invColBasis = colB, dimBlock = dJ, offset = off}
                in
                  buildBlocks (j + 1, off + dJ, blk :: acc)
                end
          in
            buildBlocks (0, 0, [])
          end
    in
      {
        disc = d,
        lev = n,
        wt = weight,
        ord = ord,
        alg = alg,
        classes = classes,
        rightOrders = rightOrders,
        unitOrders = unitOrders,
        weights = weights,
        massVal = massVal,
        connIdeals = connIdeals,
        connNorms = connNorms,
        blocks = blocks,
        totalDim = totalDim
      }
    end

  fun init {disc : IntInf.int, level : IntInf.int, weight : int} : t =
    if IntInf.<= (disc, i1) then
      MathError.raiseError (MathError.Domain, "BrandtMod.init", "discriminant must be > 1")
    else if IntInf.< (level, i1) then
      MathError.raiseError (MathError.Domain, "BrandtMod.init", "level must be >= 1")
    else if weight < 2 orelse weight mod 2 <> 0 then
      MathError.raiseError (MathError.Domain, "BrandtMod.init", "weight must be an even integer >= 2")
    else if FactorInt.gcd (disc, level) <> i1 then
      MathError.raiseError (MathError.Domain, "BrandtMod.init", "level must be coprime to discriminant")
    else
      let
        val {factors, ...} = FactorInt.factorInt disc
        val isSqf = List.all (fn (_, e) => e = 1) factors
        val ramPrimes = List.map #1 factors
      in
        if not isSqf orelse List.length ramPrimes mod 2 = 0 then
          MathError.raiseError (MathError.Domain, "BrandtMod.init",
            "discriminant must be a squarefree product of an odd number of primes")
        else
          let
            val alg = QuatAlg.fromDiscQ (ramPrimes, true)
            val omax = QuatAlg.maximalOrderQ alg
            val ord = if level = i1 then omax else QuatAlg.eichlerOrderQ (omax, level)
          in
            fromOrder (ord, weight)
          end
      end

  (* ---- Accessors ---- *)

  fun discriminant (bm : t) : IntInf.int = #disc bm
  fun level (bm : t) : IntInf.int = #lev bm
  fun fullLevel (bm : t) : IntInf.int = IntInf.* (#disc bm, #lev bm)
  fun weight (bm : t) : int = #wt bm
  fun dimension (bm : t) : int = #totalDim bm
  fun classNumber (bm : t) : int = Vector.length (#classes bm)
  fun order (bm : t) : QuatAlg.order_q = #ord bm
  fun idealClasses (bm : t) : QuatAlg.ideal_q list = Vector.foldr op:: [] (#classes bm)
  fun unitWeights (bm : t) : int vector = #weights bm
  fun mass (bm : t) : Rational.t = #massVal bm

  fun monodromyPairing (bm : t) : IntMat.t =
    if #wt bm <> 2 then
      MathError.raiseError (MathError.Domain, "BrandtMod.monodromyPairing",
        "monodromy pairing is defined for weight 2")
    else
      IntMat.diagonal (Vector.map IntInf.fromInt (#weights bm))

  (* ---- Brandt matrices, theta series, and Hecke operators ---- *)

  fun brandtMatrix0 (bm : t) : RatMat.t =
    if #wt bm <> 2 then
      MathError.raiseError (MathError.Domain, "BrandtMod.brandtMatrix0",
        "constant-term matrix B(0) is defined for weight 2")
    else
      let
        val h = classNumber bm
        val uOrds = #unitOrders bm
      in
        RatMat.fromRows (Vector.tabulate (h, fn _ =>
          Vector.tabulate (h, fn j => Rational.make (i1, IntInf.fromInt (Vector.sub (uOrds, j))))))
      end

  fun brandtMatrix (bm : t, m : int) : IntMat.t =
    if #wt bm <> 2 then
      MathError.raiseError (MathError.Domain, "BrandtMod.brandtMatrix",
        "integer Brandt matrix requires weight 2; use heckeOperator for higher weights")
    else if m < 1 then
      MathError.raiseError (MathError.Domain, "BrandtMod.brandtMatrix", "index m must be >= 1")
    else
      let
        val h = classNumber bm
        val uOrds = #unitOrders bm
        val conns = #connIdeals bm
        (* Compute representation numbers on upper triangle i <= j only! *)
        val repUpper = Vector.tabulate (h, fn i =>
          Vector.tabulate (h - i, fn dj =>
            let
              val j = i + dj
              val idl = Vector.sub (Vector.sub (conns, i), j)
              val reps = QuatAlg.representationNumbersQ (idl, m)
            in
              Vector.sub (reps, m)
            end))
        fun getRep (i, j) =
          if i <= j then Vector.sub (Vector.sub (repUpper, i), j - i)
          else Vector.sub (Vector.sub (repUpper, j), i - j)
      in
        IntMat.tabulate (h, h, fn (i, j) =>
          IntInf.div (getRep (i, j), IntInf.fromInt (Vector.sub (uOrds, j))))
      end

  fun thetaSeriesMatrix (bm : t, prec : int) : Rational.t vector vector vector =
    if #wt bm <> 2 then
      MathError.raiseError (MathError.Domain, "BrandtMod.thetaSeriesMatrix",
        "theta series matrix is defined for weight 2")
    else if prec < 0 then
      MathError.raiseError (MathError.Domain, "BrandtMod.thetaSeriesMatrix", "prec must be >= 0")
    else
      let
        val h = classNumber bm
        val uOrds = #unitOrders bm
        val conns = #connIdeals bm
        val repUpper = Vector.tabulate (h, fn i =>
          Vector.tabulate (h - i, fn dj =>
            QuatAlg.representationNumbersQ (Vector.sub (Vector.sub (conns, i), i + dj), prec)))
        fun getVec (i, j) =
          if i <= j then Vector.sub (Vector.sub (repUpper, i), j - i)
          else Vector.sub (Vector.sub (repUpper, j), i - j)
      in
        Vector.tabulate (h, fn i =>
          Vector.tabulate (h, fn j =>
            let
              val rVec = getVec (i, j)
              val eJ = IntInf.fromInt (Vector.sub (uOrds, j))
            in
              Vector.tabulate (prec + 1, fn m =>
                Rational.make (Vector.sub (rVec, m), eJ))
            end))
      end

  fun thetaSeries (bm : t, i : int, j : int, prec : int) : Rational.t vector =
    let val h = classNumber bm in
      if #wt bm <> 2 then
        MathError.raiseError (MathError.Domain, "BrandtMod.thetaSeries", "thetaSeries requires weight 2")
      else if prec < 0 orelse i < 0 orelse i >= h orelse j < 0 orelse j >= h then
        MathError.raiseError (MathError.Domain, "BrandtMod.thetaSeries", "index or precision out of range")
      else
        let
          val idl = Vector.sub (Vector.sub (#connIdeals bm, i), j)
          val rVec = QuatAlg.representationNumbersQ (idl, prec)
          val eJ = IntInf.fromInt (Vector.sub (#unitOrders bm, j))
        in
          Vector.tabulate (prec + 1, fn m => Rational.make (Vector.sub (rVec, m), eJ))
        end
    end

  (* Helper: convert lattice integer coords into quaternion element in ideal *)
  fun eltFromLatCoords (alg : QuatAlg.quat_q, bs : QuatAlg.elt_q vector, coords : IntInf.int vector) : QuatAlg.elt_q =
    let
      fun go (k, acc) =
        if k >= 4 then acc
        else
          go (k + 1, QuatAlg.addQ (alg, acc,
                QuatAlg.scaleQ (alg, Rational.fromIntInf (Vector.sub (coords, k)), Vector.sub (bs, k))))
    in
      go (0, QuatAlg.zeroQ alg)
    end

  (* Compute quadratic form value v * G * v^T *)
  fun quadVal (g : IntMat.t, v : IntInf.int vector) : IntInf.int =
    let
      fun outer (i, acc) =
        if i >= 4 then acc
        else
          let
            val vi = Vector.sub (v, i)
            fun inner (j, s) =
              if j >= 4 then s
              else inner (j + 1, IntInf.+ (s, IntInf.* (IntMat.sub (g, i, j), Vector.sub (v, j))))
          in
            outer (i + 1, IntInf.+ (acc, IntInf.* (vi, inner (0, i0))))
          end
    in
      outer (0, i0)
    end

  fun heckeOperator (bm : t, m : int) : RatMat.t =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "BrandtMod.heckeOperator", "index m must be >= 1")
    else if #wt bm = 2 then
      RatMat.fromIntMat (brandtMatrix (bm, m))
    else
      let
        val totalD = #totalDim bm
      in
        if totalD = 0 then RatMat.identity 0
        else
          let
            val h = classNumber bm
            val deg = #wt bm - 2
            val r = deg div 2
            val dimV = deg + 1
            val alg = #alg bm
            val blks = #blocks bm
            val conns = #connIdeals bm
            val cNorms = #connNorms bm
            val weights = #weights bm
            val target2m = IntInf.* (i2, IntInf.fromInt m)
            val zeroV = RatMat.fromRows (Vector.tabulate (dimV, fn _ => Vector.tabulate (dimV, fn _ => r0)))

            (* Compute block (i, j) of size d_i x d_j in column action, then transpose to row action *)
            fun blockMat (i : int, j : int) : RatMat.t =
              let
                val bi = Vector.sub (blks, i)
                val bj = Vector.sub (blks, j)
                val di = #dimBlock bi
                val dj = #dimBlock bj
              in
                if di = 0 orelse dj = 0 then
                  RatMat.fromRows (Vector.tabulate (di, fn _ => Vector.tabulate (dj, fn _ => r0)))
                else
                  let
                    val idl = Vector.sub (Vector.sub (conns, i), j)
                    val gMat = QuatAlg.gramMatrixQ idl
                    val bs = QuatAlg.idealBasisQ idl
                    val {vectors, ...} = Lattice.qfMinim {
                      gram = gMat, boundOpt = SOME target2m, maxVecsOpt = NONE
                    }
                    val exactVecs = List.filter (fn v => quadVal (gMat, v) = target2m) vectors
                    val sumRep = List.foldl (fn (v, accM) =>
                      let val x = eltFromLatCoords (alg, bs, v) in
                        RatMat.add (accM, symRepRational (alg, deg, x))
                      end) zeroV exactVecs
                    val nrm = Vector.sub (Vector.sub (cNorms, i), j)
                    val nrmPowInv = Rational.inv (Rational.pow (nrm, r))
                    val wJ = Rational.fromInt (Vector.sub (weights, j))
                    val scaled = RatMat.scale (Rational./ (nrmPowInv, wJ), sumRep)
                    (* Restrict: C_i * X = scaled * C_j  <=>  X^T * C_i^T = C_j^T * scaled^T *)
                    val rhs = RatMat.mul (scaled, #invColBasis bj)
                    val solOpt = Option.map RatMat.transpose
                      (RatMat.inverseImage (RatMat.transpose (#invColBasis bi), RatMat.transpose rhs))
                  in
                    case solOpt of
                      SOME xMat => xMat
                    | NONE =>
                        MathError.raiseError (MathError.Domain, "BrandtMod.heckeOperator",
                          "higher-weight Brandt block did not preserve invariant subspace")
                  end
              end

            val grid = Vector.tabulate (h, fn i => Vector.tabulate (h, fn j => blockMat (i, j)))
            val matArr = Array.tabulate (totalD, fn _ => Array.array (totalD, r0))
            val () =
              let
                fun fillI i =
                  if i >= h then ()
                  else
                    let
                      val bi = Vector.sub (blks, i)
                      val oi = #offset bi
                      val di = #dimBlock bi
                      fun fillJ j =
                        if j >= h then ()
                        else
                          let
                            val bj = Vector.sub (blks, j)
                            val oj = #offset bj
                            val dj = #dimBlock bj
                            val subM = Vector.sub (Vector.sub (grid, i), j)
                            fun copyR ri =
                              if ri >= di then ()
                              else
                                let
                                  val row = Array.sub (matArr, oi + ri)
                                  fun copyC cj =
                                    if cj >= dj then ()
                                    else (Array.update (row, oj + cj, RatMat.sub (subM, ri, cj)); copyC (cj + 1))
                                in
                                  copyC 0; copyR (ri + 1)
                                end
                          in
                            copyR 0; fillJ (j + 1)
                          end
                    in
                      fillJ 0; fillI (i + 1)
                    end
              in
                fillI 0
              end
            val colActionMat = RatMat.fromRows (Vector.tabulate (totalD, fn i => Array.vector (Array.sub (matArr, i))))
          in
            (* Transpose to consistent row-action convention (preserves all eigenvalues, traces, commutativity) *)
            RatMat.transpose colActionMat
          end
      end

  (* ---- Eichler trace formula (weight 2, squarefree N, gcd(m, D*N) = 1) ---- *)

  fun eichlerTrace (bm : t, m : int) : Rational.t =
    let
      val d = #disc bm
      val n = #lev bm
      val mInf = IntInf.fromInt m
      val () =
        if #wt bm <> 2 then
          MathError.raiseError (MathError.Domain, "BrandtMod.eichlerTrace", "Eichler trace requires weight 2")
        else if m < 1 then
          MathError.raiseError (MathError.Domain, "BrandtMod.eichlerTrace", "m must be >= 1")
        else if not (ArithFn.isSquareFree n) then
          MathError.raiseError (MathError.Domain, "BrandtMod.eichlerTrace", "auxiliary level N must be squarefree")
        else if FactorInt.gcd (mInf, IntInf.* (d, n)) <> i1 then
          MathError.raiseError (MathError.Domain, "BrandtMod.eichlerTrace", "m must be coprime to D*N")
        else ()
      val dPrimes = List.map #1 (#factors (FactorInt.factorInt d))
      val nPrimes = if n = i1 then [] else List.map #1 (#factors (FactorInt.factorInt n))
      val fourM = IntInf.* (i4, mInf)
      val (sMax, _) = MathBits.sqrtInt fourM
      val phiD = List.foldl (fn (p, acc) => IntInf.* (acc, IntInf.- (p, i1))) i1 dPrimes
      val psiN = List.foldl (fn (q, acc) => IntInf.* (acc, IntInf.+ (q, i1))) i1 nPrimes
      val massHalf = Rational.make (IntInf.* (phiD, psiN), IntInf.fromInt 24)
      val half = Rational.make (i1, i2)

      fun loopS (s : IntInf.int, acc : Rational.t) : Rational.t =
        if IntInf.> (s, sMax) then acc
        else
          let
            val d0 = IntInf.- (IntInf.* (s, s), fourM)
            val contrib =
              if d0 = i0 then massHalf
              else
                let
                  val (dFund, fMax) = ArithFn.coreDisc d0
                  val divs = FactorInt.divisors fMax
                  fun sumDiv (idx, subAcc) =
                    if idx >= Vector.length divs then subAcc
                    else
                      let
                        val f = Vector.sub (divs, idx)
                        val delta = IntInf.* (IntInf.* (f, f), dFund)
                        val w = if delta = IntInf.fromInt (~4) then i2
                                else if delta = IntInf.fromInt (~3) then i3
                                else i1
                        val hPrime = Rational.make (Qfb.classNo delta, w)
                        val pD = List.foldl (fn (p, prod) =>
                          if IntInf.rem (f, p) = i0 then i0
                          else IntInf.* (prod, IntInf.fromInt (1 - ArithFn.kronecker (dFund, p)))) i1 dPrimes
                        val pN = List.foldl (fn (q, prod) =>
                          if IntInf.rem (f, q) = i0 then IntInf.* (prod, i2)
                          else IntInf.* (prod, IntInf.fromInt (1 + ArithFn.kronecker (dFund, q)))) i1 nPrimes
                        val term = Rational.* (half, Rational.* (hPrime, Rational.fromIntInf (IntInf.* (pD, pN))))
                      in
                        sumDiv (idx + 1, Rational.+ (subAcc, term))
                      end
                in
                  sumDiv (0, r0)
                end
          in
            loopS (IntInf.+ (s, i1), Rational.+ (acc, contrib))
          end
    in
      loopS (IntInf.~ sMax, r0)
    end

  (* ---- Subspaces, restriction, Hecke decomposition, and eigenform q-expansions ---- *)

  fun mkSub (bm : t, basis : RatMat.t) : subspace =
    {disc = #disc bm, lev = #lev bm, wt = #wt bm, ambientDim = #totalDim bm, basis = basis}

  fun checkSub (bm : t, sub : subspace, oper : string) : unit =
    if #disc sub <> #disc bm orelse #lev sub <> #lev bm orelse #wt sub <> #wt bm
       orelse #ambientDim sub <> #totalDim bm then
      MathError.raiseError (MathError.RingMismatch, oper, "subspace does not belong to Brandt module")
    else ()

  fun eisensteinSubspace (bm : t) : subspace =
    if #wt bm > 2 then
      mkSub (bm, RatMat.fromRows (Vector.fromList []))
    else
      let
        val h = classNumber bm
        val ws = #weights bm
        val row = Vector.tabulate (h, fn j => Rational.make (i1, IntInf.fromInt (Vector.sub (ws, j))))
      in
        mkSub (bm, RatMat.fromRows (Vector.fromList [row]))
      end

  fun cuspidalSubspace (bm : t) : subspace =
    if #wt bm > 2 then
      mkSub (bm, RatMat.identity (#totalDim bm))
    else
      let
        val h = classNumber bm
      in
        if h <= 1 then mkSub (bm, RatMat.fromRows (Vector.fromList []))
        else
          mkSub (bm, RatMat.fromRows (Vector.tabulate (h - 1, fn i =>
            Vector.tabulate (h, fn j =>
              if j = 0 then Rational.fromInt (~1)
              else if j = i + 1 then r1
              else r0))))
      end

  fun subspaceDim (sub : subspace) : int = RatMat.rows (#basis sub)
  fun subspaceBasis (sub : subspace) : RatMat.t = #basis sub

  fun restrictHecke (bm : t, sub : subspace, m : int) : RatMat.t =
    let
      val () = checkSub (bm, sub, "BrandtMod.restrictHecke")
      val () =
        if m < 1 then
          MathError.raiseError (MathError.Domain, "BrandtMod.restrictHecke", "m must be >= 1")
        else ()
      val u = #basis sub
      val r = RatMat.rows u
    in
      if r = 0 then RatMat.identity 0
      else
        let
          val tm = heckeOperator (bm, m)
          val uTm = RatMat.mul (u, tm)
        in
          (* Row-action restriction: T_sub * U = U * T_m *)
          case RatMat.inverseImage (u, uTm) of
            SOME tSub => tSub
          | NONE =>
              MathError.raiseError (MathError.DimensionMismatch, "BrandtMod.restrictHecke",
                "subspace is not Hecke-invariant")
        end
    end

  fun evalPolyMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val d = RatPoly.degree p
    in
      if n = 0 then a
      else if d < 0 then RatMat.scale (r0, a)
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
          loop (d - 1, RatMat.scale (RatPoly.coeff (p, d), idN))
        end
    end

  fun sturmBound (bm : t) : int =
    let
      val dn = fullLevel bm
      val {factors, ...} = FactorInt.factorInt dn
      val psi = List.foldl (fn ((p, e), acc) =>
        let
          fun pow (b, k, a) = if k <= 0 then a else pow (b, k - 1, IntInf.* (a, b))
        in
          IntInf.* (acc, IntInf.* (pow (p, e - 1, i1), IntInf.+ (p, i1)))
        end) i1 factors
      val bInf = IntInf.+ (IntInf.div (IntInf.* (IntInf.fromInt (#wt bm), psi), IntInf.fromInt 12), i2)
    in
      Int.max (11, IntInf.toInt bInf)
    end

  fun decompose (bm : t, subOpt : subspace option) : subspace list =
    let
      val initSubs =
        case subOpt of
          SOME sub =>
            let val () = checkSub (bm, sub, "BrandtMod.decompose") in
              if subspaceDim sub = 0 then [] else [sub]
            end
        | NONE =>
            let
              val eSub = eisensteinSubspace bm
              val cSub = cuspidalSubspace bm
              val parts =
                (if subspaceDim eSub > 0 then [eSub] else []) @
                (if subspaceDim cSub > 0 then [cSub] else [])
            in
              parts
            end
      val dn = fullLevel bm
      val bound = Int.min (47, Int.max (17, sturmBound bm))
      val allPrimes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt bound))
      val (goodP, badP) = List.partition (fn p => IntInf.rem (dn, p) <> i0) allPrimes
      val primeList = List.map IntInf.toInt (goodP @ badP)

      fun refine ([], subs) = List.map #1 subs
        | refine (p :: ps, subs) =
            if List.all (fn (s, done) => done orelse subspaceDim s <= 1) subs then List.map #1 subs
            else
              let
                val nextSubs = List.concat (List.map (fn (s, done) =>
                  if done orelse subspaceDim s <= 1 then [(s, true)]
                  else
                    let
                      val tp = restrictHecke (bm, s, p)
                      val cp = RatMat.charPoly tp
                      val (_, facs) = PolyFactor.factorRatPoly cp
                    in
                      case facs of
                        [(_, 1)] => [(s, true)]
                      | [_] => [(s, false)]
                      | _ =>
                          List.foldr (fn ((irred, mult), acc) =>
                            let
                              val polyPow = RatPoly.pow (irred, mult)
                              val kerRows = RatMat.ker (evalPolyMat (polyPow, tp))
                            in
                              if RatMat.rows kerRows > 0 then
                                (mkSub (bm, RatMat.mul (kerRows, #basis s)), mult = 1) :: acc
                              else acc
                            end) [] facs
                    end) subs)
              in
                refine (ps, nextSubs)
              end
    in
      refine (primeList, List.map (fn s => (s, subspaceDim s <= 1)) initSubs)
    end

  fun eigenformQExpansion (bm : t, sub : subspace, maxN : int) : eigen_qexp =
    let
      val () = checkSub (bm, sub, "BrandtMod.eigenformQExpansion")
      val d = subspaceDim sub
      val () =
        if maxN < 0 then
          MathError.raiseError (MathError.Domain, "BrandtMod.eigenformQExpansion", "maxN must be >= 0")
        else if d = 0 then
          MathError.raiseError (MathError.Domain, "BrandtMod.eigenformQExpansion", "subspace is zero-dimensional")
        else ()
    in
      if maxN = 0 then {fieldPoly = RatPoly.x, coeffs = Vector.fromList []}
      else if d = 1 then
        let
          val coeffs = Vector.tabulate (maxN, fn i =>
            let val tm = restrictHecke (bm, sub, i + 1) in
              RatPoly.const (RatMat.sub (tm, 0, 0))
            end)
        in
          {fieldPoly = RatPoly.x, coeffs = coeffs}
        end
      else
        let
          val searchPrimes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt (Int.max (maxN, 29))))
          val zeroD = RatMat.scale (r0, RatMat.identity d)
          fun findPrim ([], curMat) =
                let val cp = RatMat.charPoly curMat in
                  if PolyFactor.isIrreducibleRat cp then (curMat, cp)
                  else MathError.raiseError (MathError.Domain, "BrandtMod.eigenformQExpansion",
                         "subspace is not Hecke-irreducible")
                end
            | findPrim (pInf :: ps, curMat) =
                let
                  val p = IntInf.toInt pInf
                  val tp = restrictHecke (bm, sub, p)
                  val cpTp = RatMat.charPoly tp
                in
                  if PolyFactor.isIrreducibleRat cpTp then (tp, cpTp)
                  else
                    let
                      fun tryCs [] = findPrim (ps, RatMat.add (RatMat.scale (r2, curMat), tp))
                        | tryCs (c :: cs) =
                            let
                              val cand = RatMat.add (RatMat.scale (Rational.fromInt c, curMat), tp)
                              val cpC = RatMat.charPoly cand
                            in
                              if PolyFactor.isIrreducibleRat cpC then (cand, cpC) else tryCs cs
                            end
                    in
                      tryCs [1, 2, 3, 5, 7]
                    end
                end
          val (primMat, minPoly) = findPrim (searchPrimes, zeroD)
          (* Build d x d^2 row matrix whose j-th row is vec(primMat^j) *)
          fun buildPows (j, cur, acc) =
            if j >= d then Vector.fromList (List.rev acc)
            else buildPows (j + 1, RatMat.mul (cur, primMat), cur :: acc)
          val powMats = buildPows (0, RatMat.identity d, [])
          val basisRows = RatMat.fromRows (Vector.tabulate (d, fn j =>
            let val pj = Vector.sub (powMats, j) in
              Vector.tabulate (d * d, fn rc => RatMat.sub (pj, rc div d, rc mod d))
            end))
          fun expressOp (opMat : RatMat.t) : RatPoly.t =
            let
              val rhsRow = RatMat.fromRows (Vector.fromList [
                Vector.tabulate (d * d, fn rc => RatMat.sub (opMat, rc div d, rc mod d))
              ])
            in
              case RatMat.inverseImage (basisRows, rhsRow) of
                SOME sol =>
                  RatPoly.fromCoeffs (Vector.tabulate (d, fn j => RatMat.sub (sol, 0, j)))
              | NONE =>
                  MathError.raiseError (MathError.Domain, "BrandtMod.eigenformQExpansion",
                    "Hecke operator does not lie in polynomial algebra of primitive element")
            end
          val coeffs = Vector.tabulate (maxN, fn i => expressOp (restrictHecke (bm, sub, i + 1)))
        in
          {fieldPoly = minPoly, coeffs = coeffs}
        end
    end
end
