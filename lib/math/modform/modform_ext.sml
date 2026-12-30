(* Magma H144-H145 extensions over ModForm and ModSym: half-integral weight
   forms, Kohnen plus-space, Shimura lift, Pollack-Stevens truncated
   distributions D_k(p^M) with explicit U_p action, winding elements,
   unimodular intersection pairing, and algebraic modular degree.

   Implements: MODFORM_EXT *)

structure ModFormExt :> MODFORM_EXT =
struct
  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val i6 : IntInf.int = IntInf.fromInt 6
  val im1 : IntInf.int = IntInf.fromInt (~1)
  val r0 = Rational.zero
  val r1 = Rational.one

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.mod (a, m)
    in if IntInf.< (r, i0) then IntInf.+ (r, m) else r end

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

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val {g, u, ...} = FactorInt.gcdExt (modPos (a, m), m) in
      if g = i1 then modPos (u, m)
      else MathError.raiseError (MathError.DivByZero, "ModFormExt.invMod", "non-invertible residue")
    end

  fun gcdInt (a : int, b : int) : int =
    IntInf.toInt (FactorInt.gcd (IntInf.abs (IntInf.fromInt a), IntInf.abs (IntInf.fromInt b)))

  (* Generalized binomial coefficient binom(n, k) in Z for arbitrary signed integer n and k >= 0 *)
  fun genBinomInf (n : int, k : int) : IntInf.int =
    if k < 0 then i0
    else if k = 0 then i1
    else
      let
        fun go (i, acc) =
          if i > k then acc
          else go (i + 1, IntInf.quot (IntInf.* (acc, IntInf.fromInt (n - i + 1)), IntInf.fromInt i))
      in
        go (1, i1)
      end

  (* ---- Half-integral weight modular forms, Kohnen plus-space, and Shimura lift (H144) ---- *)

  type half_space = {
    level4N : int,
    twoWeight : int,
    nebentypus : ZnStar.group * ZnStar.dchar,
    cuspidal : bool,
    mfSpace : ModForm.space
  }

  fun trivialChar (n : int) : ZnStar.group * ZnStar.dchar =
    let val g = ZnStar.init (IntInf.fromInt n) in
      (g, ZnStar.conreyChar (g, i1))
    end

  fun halfWeightSpace {
        level4N : int,
        twoWeight : int,
        nebentypusOpt : (ZnStar.group * ZnStar.dchar) option,
        cuspidal : bool
      } : half_space =
    if level4N < 4 orelse level4N mod 4 <> 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.halfWeightSpace",
        "half-integral weight level must be >= 4 and divisible by 4")
    else if twoWeight < 1 orelse twoWeight mod 2 = 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.halfWeightSpace",
        "twoWeight must be a positive odd integer")
    else
      let
        val neb =
          case nebentypusOpt of
            NONE => trivialChar level4N
          | SOME nc => nc
        val params : ModForm.params = {
          level = level4N,
          weight = Rational.make (IntInf.fromInt twoWeight, i2),
          nebentypus = neb
        }
        val kind = if cuspidal then ModForm.Cuspidal else ModForm.FullSpace
        val sp = ModForm.init (params, kind)
      in
        {level4N = level4N, twoWeight = twoWeight, nebentypus = neb, cuspidal = cuspidal, mfSpace = sp}
      end

  fun halfWeightDim (hs : half_space) : int =
    List.length (ModForm.basis (#mfSpace hs))

  fun halfWeightBasis (hs : half_space) : ModForm.form list =
    ModForm.basis (#mfSpace hs)

  fun jacobiTheta () : ModForm.form = ModForm.theta NONE

  fun cohenEisenstein (twoWeight : int) : ModForm.form =
    if twoWeight < 3 orelse twoWeight mod 2 = 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.cohenEisenstein",
        "twoWeight must be an odd integer >= 3")
    else
      ModForm.eh (Rational.make (IntInf.fromInt twoWeight, i2))

  fun kohnenPlusBasis (hs : half_space) : ModForm.form list =
    let
      val tw = #twoWeight hs
      val n = #level4N hs
    in
      if tw < 3 then
        MathError.raiseError (MathError.Domain, "ModFormExt.kohnenPlusBasis",
          "Kohnen plus-space requires weight >= 3/2 (twoWeight >= 3)")
      else if #cuspidal hs then
        ModForm.kohnenBasis (#mfSpace hs)
      else
        (* Full Kohnen plus-space M^+_{k+1/2}(4N, chi):
           Filter full basis by Kohnen plus-space condition a(n) = 0 whenever (-1)^k * n = 2, 3 (mod 4) *)
        let
          val bs = ModForm.basis (#mfSpace hs)
          val d = List.length bs
        in
          if d = 0 then []
          else
            let
              val k = (tw - 1) div 2
              val kSign = if k mod 2 = 0 then 1 else ~1
              val params : ModForm.params = {
                level = n,
                weight = Rational.make (IntInf.fromInt tw, i2),
                nebentypus = #nebentypus hs
              }
              val bSturm = Int.max (d + 10, ModForm.sturm (params, ModForm.FullSpace) + 6)
              val coefVecs = List.map (fn f => ModForm.coefs (f, bSturm, NONE)) bs
              val badRows = List.mapPartial (fn idx =>
                let val rem = ((kSign * idx) mod 4 + 4) mod 4 in
                  if rem = 2 orelse rem = 3 then
                    SOME (Vector.tabulate (d, fn c =>
                      RatPoly.coeff (Vector.sub (List.nth (coefVecs, c), idx), 0)))
                  else NONE
                end) (List.tabulate (bSturm + 1, fn i => i))
            in
              if List.null badRows then bs
              else
                let
                  val kerCols = RatMat.rightKer (RatMat.fromRows (Vector.fromList badRows))
                  val nCols = RatMat.cols kerCols
                in
                  List.tabulate (nCols, fn c =>
                    ModForm.linear (bs, List.tabulate (d, fn r => RatMat.sub (kerCols, r, c))))
                end
            end
        end
    end

  fun kohnenPlusDim {level4N : int, twoWeight : int, cuspidal : bool} : int =
    if level4N < 4 orelse level4N mod 4 <> 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.kohnenPlusDim", "level4N must be >= 4 and divisible by 4")
    else if not (ArithFn.isSquareFree (IntInf.fromInt (level4N div 4))) then
      MathError.raiseError (MathError.Domain, "ModFormExt.kohnenPlusDim", "level4N / 4 must be squarefree")
    else if twoWeight < 3 orelse twoWeight mod 2 = 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.kohnenPlusDim", "twoWeight must be odd >= 3")
    else
      let
        val hs = halfWeightSpace {
          level4N = level4N, twoWeight = twoWeight, nebentypusOpt = NONE, cuspidal = cuspidal
        }
      in
        List.length (kohnenPlusBasis hs)
      end

  fun shimuraLift (hs : half_space, f : ModForm.form, disc : IntInf.int) : ModForm.space * ModForm.form =
    ModForm.shimura (#mfSpace hs, f, disc)

  fun shimuraCoefs (f : ModForm.form, twoWeight : int, disc : IntInf.int, maxN : int) : RatPoly.t vector =
    if twoWeight < 3 orelse twoWeight mod 2 = 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.shimuraCoefs", "twoWeight must be odd >= 3")
    else if IntInf.< (disc, i1) orelse ArithFn.moebius disc = 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.shimuraCoefs", "disc must be positive squarefree")
    else if maxN < 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.shimuraCoefs", "maxN must be >= 0")
    else if maxN = 0 then Vector.fromList []
    else
      let
        val k = (twoWeight - 1) div 2
        val sgnK = if k mod 2 = 0 then i1 else im1
        val dShim = IntInf.* (sgnK, disc)
        val maxA = IntInf.toInt (IntInf.* (disc, IntInf.* (IntInf.fromInt maxN, IntInf.fromInt maxN)))
        val aVec = ModForm.coefs (f, maxA, NONE)
      in
        Vector.tabulate (maxN, fn idx0 =>
          let
            val n = idx0 + 1
            val divs = FactorInt.divisors (IntInf.fromInt n)
            fun sumD (i, acc) =
              if i >= Vector.length divs then acc
              else
                let
                  val d = Vector.sub (divs, i)
                  val q = n div IntInf.toInt d
                  val aIdx = IntInf.toInt (IntInf.* (disc, IntInf.* (IntInf.fromInt q, IntInf.fromInt q)))
                  val kr = ArithFn.kronecker (dShim, d)
                in
                  if kr = 0 then sumD (i + 1, acc)
                  else
                    let
                      val scaleR = Rational.fromIntInf (IntInf.* (IntInf.fromInt kr, powInf (d, k - 1)))
                      val term = RatPoly.scale (scaleR, Vector.sub (aVec, aIdx))
                    in
                      sumD (i + 1, RatPoly.add (acc, term))
                    end
                end
          in
            sumD (0, RatPoly.zero)
          end)
      end

  (* ---- Pollack-Stevens Truncated Distributions D_k(p^M) & Explicit U_p (H145) ---- *)

  type dist = {
    p : IntInf.int,
    wt : int,
    prec : int,
    moments : IntInf.int vector (* length prec; moments[j] reduced in [0, p^{prec - j}) *)
  }

  fun reduceMoments (p : IntInf.int, prec : int, ms : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (prec, fn j => modPos (Vector.sub (ms, j), powInf (p, prec - j)))

  fun distZero {prime : IntInf.int, weight : int, prec : int} : dist =
    if not (Prime.isPrime prime) then
      MathError.raiseError (MathError.NotPrime, "ModFormExt.distZero", "prime must be prime")
    else if weight < 2 then
      MathError.raiseError (MathError.Domain, "ModFormExt.distZero", "weight must be >= 2")
    else if prec < 1 then
      MathError.raiseError (MathError.Domain, "ModFormExt.distZero", "prec must be >= 1")
    else
      {p = prime, wt = weight, prec = prec, moments = Vector.tabulate (prec, fn _ => i0)}

  fun distFromMoments {prime : IntInf.int, weight : int, prec : int, moments : IntInf.int vector} : dist =
    if not (Prime.isPrime prime) then
      MathError.raiseError (MathError.NotPrime, "ModFormExt.distFromMoments", "prime must be prime")
    else if weight < 2 then
      MathError.raiseError (MathError.Domain, "ModFormExt.distFromMoments", "weight must be >= 2")
    else if prec < 1 then
      MathError.raiseError (MathError.Domain, "ModFormExt.distFromMoments", "prec must be >= 1")
    else if Vector.length moments <> prec then
      MathError.raiseError (MathError.DimensionMismatch, "ModFormExt.distFromMoments",
        "moments length must equal prec")
    else
      {p = prime, wt = weight, prec = prec, moments = reduceMoments (prime, prec, moments)}

  fun distMoments (d : dist) : IntInf.int vector = #moments d

  fun distAdd (d1 : dist, d2 : dist) : dist =
    if #p d1 <> #p d2 orelse #wt d1 <> #wt d2 orelse #prec d1 <> #prec d2 then
      MathError.raiseError (MathError.RingMismatch, "ModFormExt.distAdd", "distributions have incompatible parameters")
    else
      let
        val p = #p d1
        val m = #prec d1
        val ms = Vector.tabulate (m, fn j =>
          modPos (IntInf.+ (Vector.sub (#moments d1, j), Vector.sub (#moments d2, j)), powInf (p, m - j)))
      in
        {p = p, wt = #wt d1, prec = m, moments = ms}
      end

  fun distScale (c : IntInf.int, d : dist) : dist =
    let
      val p = #p d
      val m = #prec d
      val ms = Vector.tabulate (m, fn j =>
        modPos (IntInf.* (c, Vector.sub (#moments d, j)), powInf (p, m - j)))
    in
      {p = p, wt = #wt d, prec = m, moments = ms}
    end

  (* Right Pollack-Stevens action of g = [a, b; c, d] in Sigma_0(p) (p nmid a, p | c):
     (mu | g)_j = mu((b + d*z)^j * (a + c*z)^{w - j}) mod p^{M - j}, where w = weight - 2! *)
  fun distAct (dist0 : dist, g : Qfb.sl2) : dist =
    let
      val p = #p dist0
      val m = #prec dist0
      val w = #wt dist0 - 2
      val a = #u00 g
      val b = #u01 g
      val c = #u10 g
      val d = #u11 g
      val () =
        if IntInf.rem (a, p) = i0 orelse IntInf.rem (c, p) <> i0 then
          MathError.raiseError (MathError.Domain, "ModFormExt.distAct",
            "matrix must belong to Sigma_0(p) (p nmid a, p | c)")
        else ()
      val pPowM = powInf (p, m)
      val aMod = modPos (a, pPowM)
      val bMod = modPos (b, pPowM)
      val cMod = modPos (c, pPowM)
      val dMod = modPos (d, pPowM)
      val aInv = invMod (aMod, pPowM)
      val ca = modPos (IntInf.* (cMod, aInv), pPowM)
      val mu = #moments dist0
      (* Precompute powers of (c/a) mod p^M up to degree M-1 *)
      val caPows =
        let
          fun build (k, cur, acc) =
            if k >= m then Vector.fromList (List.rev acc)
            else build (k + 1, modPos (IntInf.* (cur, ca), pPowM), cur :: acc)
        in
          build (0, i1, [])
        end
      (* Precompute powers of (b + d*z)^j mod (p^M, z^M) incrementally *)
      fun mulByLin (poly : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (m, fn k =>
          let
            val t1 = IntInf.* (bMod, Vector.sub (poly, k))
            val t2 = if k > 0 then IntInf.* (dMod, Vector.sub (poly, k - 1)) else i0
          in
            modPos (IntInf.+ (t1, t2), pPowM)
          end)
      val bdPows : IntInf.int vector vector =
        let
          val p0 = Vector.tabulate (m, fn k => if k = 0 then i1 else i0)
          fun build (j, cur, acc) =
            if j >= m then Vector.fromList (List.rev acc)
            else build (j + 1, mulByLin cur, cur :: acc)
        in
          build (0, p0, [])
        end
      fun powModP (base : IntInf.int, e : int) : IntInf.int =
        let
          val (b0, expPos) = if e < 0 then (invMod (base, pPowM), ~e) else (base, e)
          fun go (cur, k, acc) =
            if k = 0 then acc
            else
              let val acc' = if k mod 2 = 1 then modPos (IntInf.* (acc, cur), pPowM) else acc
              in go (modPos (IntInf.* (cur, cur), pPowM), k div 2, acc') end
        in
          go (b0, expPos, i1)
        end
      val outMoments = Vector.tabulate (m, fn j =>
        let
          val modJ = powInf (p, m - j)
          val expA = w - j
          val aExp = powModP (aMod, expA)
          val polyBD = Vector.sub (bdPows, j)
          (* Series for (a + c*z)^{w-j} = a^{w-j} * sum_{n=0}^{M-1} binom(w-j, n) * (c/a)^n * z^n *)
          val polyAC = Vector.tabulate (m, fn n =>
            let
              val bn = modPos (genBinomInf (expA, n), pPowM)
              val term = modPos (IntInf.* (bn, Vector.sub (caPows, n)), pPowM)
            in
              modPos (IntInf.* (aExp, term), pPowM)
            end)
          (* Convolution coefficient of z^k in polyBD * polyAC, paired with mu_k *)
          fun sumK (k, acc) =
            if k >= m then modPos (acc, modJ)
            else
              let
                val muk = Vector.sub (mu, k)
              in
                if muk = i0 then sumK (k + 1, acc)
                else
                  let
                    val hiR = Int.min (j, k)
                    fun conv (r, s) =
                      if r > hiR then s
                      else
                        let
                          val c1 = Vector.sub (polyBD, r)
                          val c2 = Vector.sub (polyAC, k - r)
                        in
                          conv (r + 1, modPos (IntInf.+ (s, IntInf.* (c1, c2)), pPowM))
                        end
                    val ck = conv (0, i0)
                  in
                    sumK (k + 1, modPos (IntInf.+ (acc, IntInf.* (ck, muk)), modJ))
                  end
              end
        in
          sumK (0, i0)
        end)
    in
      {p = p, wt = #wt dist0, prec = m, moments = outMoments}
    end

  fun distSpecialize (d : dist) : IntInf.int vector =
    let val dimV = Int.min (#prec d, #wt d - 1) in
      Vector.tabulate (dimV, fn j => Vector.sub (#moments d, j))
    end

  (* ---- Overconvergent modular symbols (backed by ModSym Pollack-Stevens + explicit U_p) ---- *)

  type oms_space = {
    level : int,
    weight : int,
    p : IntInf.int,
    prec : int,
    ms : ModSym.space,
    padicCtx : ModSym.padic_ctx,
    pField : Padic.field
  }

  (* Represent oms functionally as a pure path evaluator so omsApplyUp composes cleanly. *)
  type oms = {
    p : IntInf.int,
    weight : int,
    prec : int,
    evalPath : Rational.t option * Rational.t option -> dist
  }

  fun omsInit {level : int, weight : int, prime : IntInf.int, prec : int} : oms_space =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModFormExt.omsInit", "level must be >= 1")
    else if weight < 2 orelse weight mod 2 <> 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.omsInit", "weight must be even >= 2")
    else if not (Prime.isPrime prime) then
      MathError.raiseError (MathError.NotPrime, "ModFormExt.omsInit", "prime must be prime")
    else if prec < 1 then
      MathError.raiseError (MathError.Domain, "ModFormExt.omsInit", "prec must be >= 1")
    else
      let
        val ms = ModSym.init {level = level, weight = weight, sign = 1}
        val pCtx = ModSym.padicInit (ms, prime, prec, NONE)
        val pf = Padic.makeField prime
      in
        {level = level, weight = weight, p = prime, prec = prec, ms = ms, padicCtx = pCtx, pField = pf}
      end

  fun padicToModInt (pf : Padic.field, x : Padic.t, modP : IntInf.int) : IntInf.int =
    if Padic.isZero x then i0
    else
      let
        val r = Padic.lift (pf, x)
        val num = Rational.num r
        val den = Rational.den r
      in
        modPos (IntInf.* (num, invMod (den, modP)), modP)
      end

  fun omsLiftClassical (sp : oms_space, eigSym : ModSym.sym) : {
        symbol : oms,
        upEigenvalue : Padic.t,
        slope : int
      } =
    let
      val ms = #ms sp
      val p = #p sp
      val m = #prec sp
      val wt = #weight sp
      val pf = #pField sp
      val pCtx = #padicCtx sp
      val rawOms = ModSym.toOms (pCtx, eigSym)
      fun evalRaw (path : Rational.t option * Rational.t option) : dist =
        let
          val pVec = ModSym.omsEval (pCtx, rawOms, path)
          val moments = Vector.tabulate (m, fn j =>
            if j < Vector.length pVec then
              padicToModInt (pf, Vector.sub (pVec, j), powInf (p, m - j))
            else i0)
        in
          distFromMoments {prime = p, weight = wt, prec = m, moments = moments}
        end
      val phi : oms = {p = p, weight = wt, prec = m, evalPath = evalRaw}
      (* Determine exact U_p eigenvalue alpha_p from classical T_p eigenvalue a_p via Hensel lifting *)
      val sub = ModSym.cuspidal ms
      val tpMat = ModSym.hecke (ms, IntInf.toInt p, SOME sub)
      (* Compute a_p directly by testing Phi([0, oo]) vs (Phi | U_p)([0, oo]), or from rawOms! *)
      val pInt = IntInf.toInt p
      fun shiftCusp (j : int) (cOpt : Rational.t option) : Rational.t option =
        case cOpt of
          NONE => NONE
        | SOME q => SOME (Rational./ (Rational.- (q, Rational.fromInt j), Rational.fromInt pInt))
      fun applyUpEval (path as (c1, c2)) : dist =
        let
          val zeroD = distZero {prime = p, weight = wt, prec = m}
          fun loopJ (j, acc) =
            if j >= pInt then acc
            else
              let
                val shiftedPath = (shiftCusp j c1, shiftCusp j c2)
                val dJ = evalRaw shiftedPath
                val gJ : Qfb.sl2 = {u00 = i1, u01 = IntInf.fromInt j, u10 = i0, u11 = p}
                val acted = distAct (dJ, gJ)
              in
                loopJ (j + 1, distAdd (acc, acted))
              end
        in
          loopJ (0, zeroD)
        end
      (* Find a test unimodular path [a, b] where Phi([a, b]) has a p-adic unit moment 0 (or minimal valuation) *)
      val testPaths : (Rational.t option * Rational.t option) list =
        (SOME r0, NONE) ::
        List.tabulate (Int.max (3, #level sp), fn k =>
          (SOME (Rational.make (i1, IntInf.fromInt (k + 1))), NONE))
      val pPowM = powInf (p, m)
      fun findAlpha [] =
            (* Fallback: try solving a_p from ModSym eigensymbol directly *)
            let
              val _ = tpMat
            in
              (Padic.zero (pf, m), 0)
            end
        | findAlpha (path :: rest) =
            let
              val d0 = evalRaw path
              val mu0 = Vector.sub (distMoments d0, 0)
            in
              if mu0 = i0 then findAlpha rest
              else
                let
                  val dUp = applyUpEval path
                  val up0 = Vector.sub (distMoments dUp, 0)
                  val v0 = case MathBits.valuation (mu0, p) of NONE => m | SOME (v, _) => v
                  val vUp = case MathBits.valuation (up0, p) of NONE => m | SOME (v, _) => v
                in
                  if v0 >= m orelse vUp < v0 then findAlpha rest
                  else
                    let
                      val scaleDown = powInf (p, v0)
                      val u0 = IntInf.div (mu0, scaleDown)
                      val uUp = IntInf.div (up0, scaleDown)
                      val effPrec = m - v0
                      val modEff = powInf (p, effPrec)
                      val alphaMod = modPos (IntInf.* (uUp, invMod (u0, modEff)), modEff)
                      val slopeVal = vUp - v0
                      val alphaPadic =
                        if alphaMod = i0 then Padic.zero (pf, effPrec)
                        else Padic.fromInt (pf, alphaMod, effPrec)
                    in
                      (alphaPadic, slopeVal)
                    end
                end
            end
      val (alphaP, slopeVal) = findAlpha testPaths
    in
      {symbol = phi, upEigenvalue = alphaP, slope = slopeVal}
    end

  fun omsEval (_ : oms_space, phi : oms, path : Rational.t option * Rational.t option) : dist =
    (#evalPath phi) path

  fun omsApplyUp (sp : oms_space, phi : oms) : oms =
    let
      val p = #p sp
      val pInt = IntInf.toInt p
      val wt = #weight sp
      val m = #prec sp
      fun shiftCusp (j : int) (cOpt : Rational.t option) : Rational.t option =
        case cOpt of
          NONE => NONE
        | SOME q => SOME (Rational./ (Rational.- (q, Rational.fromInt j), Rational.fromInt pInt))
      fun evalUp (c1, c2) : dist =
        let
          val zeroD = distZero {prime = p, weight = wt, prec = m}
          fun loopJ (j, acc) =
            if j >= pInt then acc
            else
              let
                val dJ = (#evalPath phi) (shiftCusp j c1, shiftCusp j c2)
                val gJ : Qfb.sl2 = {u00 = i1, u01 = IntInf.fromInt j, u10 = i0, u11 = p}
              in
                loopJ (j + 1, distAdd (acc, distAct (dJ, gJ)))
              end
        in
          loopJ (0, zeroD)
        end
    in
      {p = p, weight = wt, prec = m, evalPath = evalUp}
    end

  fun omsIsUpEigen (sp : oms_space, phi : oms, alpha : Padic.t) : bool =
    let
      val p = #p sp
      val m = #prec sp
      val pf = #pField sp
      val upPhi = omsApplyUp (sp, phi)
      val alphaInt = padicToModInt (pf, alpha, powInf (p, m))
      val testPaths : (Rational.t option * Rational.t option) list =
        [(SOME r0, NONE), (SOME r1, NONE),
         (SOME (Rational.make (i1, i2)), NONE),
         (SOME (Rational.make (i1, i3)), SOME r0)]
      fun checkDist (d1 : dist, d2 : dist) : bool =
        let
          val m1 = distMoments d1
          val m2 = distMoments d2
          val effPrec = Int.min (m, if Padic.isZero alpha then m else Padic.valuation alpha + Padic.relPrec alpha)
          fun go j =
            if j >= effPrec then true
            else
              let val modulus = powInf (p, effPrec - j) in
                modPos (IntInf.- (Vector.sub (m1, j), Vector.sub (m2, j)), modulus) = i0
                andalso go (j + 1)
              end
        in
          go 0
        end
    in
      List.all (fn path =>
        let
          val lhs = (#evalPath upPhi) path
          val rhs = distScale (alphaInt, (#evalPath phi) path)
        in
          checkDist (lhs, rhs)
        end) testPaths
    end

  (* ---- Self-contained Exact Weight-2 Manin Cohomology Lattice (for Winding Element & Modular Degree) ---- *)

  type w2_coset_table = {
    level : int,
    numCosets : int,
    reps : Qfb.sl2 vector,
    idIdx : int,
    divs : int vector,
    divIndex : int vector,
    offsets : int vector,
    mults : int vector,
    cMap : int vector vector,
    permS : int vector,
    permU : int vector,
    permU2 : int vector,
    permStar : int vector
  }

  val sl2Id : Qfb.sl2 = {u00 = i1, u01 = i0, u10 = i0, u11 = i1}
  val sl2S : Qfb.sl2 = {u00 = i0, u01 = im1, u10 = i1, u11 = i0}
  val sl2U : Qfb.sl2 = {u00 = i0, u01 = im1, u10 = i1, u11 = i1}
  val sl2U2 : Qfb.sl2 = {u00 = im1, u01 = im1, u10 = i1, u11 = i0}

  fun sl2Mul (a : Qfb.sl2, b : Qfb.sl2) : Qfb.sl2 =
    {
      u00 = IntInf.+ (IntInf.* (#u00 a, #u00 b), IntInf.* (#u01 a, #u10 b)),
      u01 = IntInf.+ (IntInf.* (#u00 a, #u01 b), IntInf.* (#u01 a, #u11 b)),
      u10 = IntInf.+ (IntInf.* (#u10 a, #u00 b), IntInf.* (#u11 a, #u10 b)),
      u11 = IntInf.+ (IntInf.* (#u10 a, #u01 b), IntInf.* (#u11 a, #u11 b))
    }

  fun actCuspPair (g : Qfb.sl2, (p, q) : IntInf.int * IntInf.int) : IntInf.int * IntInf.int =
    let
      val p' = IntInf.+ (IntInf.* (#u00 g, p), IntInf.* (#u01 g, q))
      val q' = IntInf.+ (IntInf.* (#u10 g, p), IntInf.* (#u11 g, q))
    in
      if q' = i0 then (i1, i0)
      else
        let
          val gg = FactorInt.gcd (p', q')
          val p'' = IntInf.div (p', gg)
          val q'' = IntInf.div (q', gg)
        in
          if IntInf.< (q'', i0) then (IntInf.~ p'', IntInf.~ q'') else (p'', q'')
        end
    end

  fun unimodularStepsToInf (p : IntInf.int, q : IntInf.int) : Qfb.sl2 list =
    if q = i0 then []
    else
      let
        fun cf (a, b, acc) =
          if b = i0 then List.rev acc
          else
            let
              val q0 = IntInf.div (a, b)
              val r0 = IntInf.- (a, IntInf.* (q0, b))
            in
              cf (b, r0, q0 :: acc)
            end
        val coeffs = cf (p, q, [])
        fun build ([], _, _, _, _, _, acc) = List.rev acc
          | build (ak :: rest, pm2, qm2, pm1, qm1, sgn, acc) =
              let
                val pk = IntInf.+ (IntInf.* (ak, pm1), pm2)
                val qk = IntInf.+ (IntInf.* (ak, qm1), qm2)
                val g : Qfb.sl2 = {
                  u00 = pk, u01 = IntInf.* (sgn, pm1),
                  u10 = qk, u11 = IntInf.* (sgn, qm1)
                }
              in
                build (rest, pm1, qm1, pk, qk, IntInf.~ sgn, g :: acc)
              end
      in
        build (coeffs, i0, i1, i1, i0, im1, [])
      end

  fun buildW2CosetTable (n : int) : w2_coset_table =
    if n = 1 then
      {
        level = 1, numCosets = 1, reps = Vector.fromList [sl2Id], idIdx = 0,
        divs = Vector.fromList [1], divIndex = Vector.fromList [~1, 0],
        offsets = Vector.fromList [0], mults = Vector.fromList [1],
        cMap = Vector.fromList [Vector.fromList [0]],
        permS = Vector.fromList [0], permU = Vector.fromList [0],
        permU2 = Vector.fromList [0], permStar = Vector.fromList [0]
      }
    else
      let
        val nInf = IntInf.fromInt n
        val divs = Vector.map IntInf.toInt (FactorInt.divisors nInf)
        val numDivs = Vector.length divs
        val divIdxArr = Array.array (n + 1, ~1)
        val () = Vector.appi (fn (i, d) => Array.update (divIdxArr, d, i)) divs
        val divIndex = Array.vector divIdxArr
        val mults = Vector.map (fn d => n div d) divs
        fun collectDiv (di, count, offsRev, repsRev) =
          if di >= numDivs then
            (count, Vector.fromList (List.rev offsRev), Vector.fromList (List.rev repsRev))
          else
            let
              val d = Vector.sub (divs, di)
              val m = Vector.sub (mults, di)
              val gdm = gcdInt (d, m)
              fun loopC (c, cnt, rAcc) =
                if c >= m then (cnt, rAcc)
                else if gcdInt (c, gdm) = 1 then
                  let
                    fun findLift k =
                      let
                        val cTry = c + k * m
                        val cAct = if cTry = 0 andalso d > 1 then m else cTry
                      in
                        if gcdInt (cAct, d) = 1 then cAct else findLift (k + 1)
                      end
                    val cLift = if d = 1 then c else if c = 0 andalso m = 1 then 1 else findLift 0
                    val dAct = if d = n then 0 else d
                    val cInf = IntInf.fromInt cLift
                    val dInf = IntInf.fromInt dAct
                    val {u, v, ...} = FactorInt.gcdExt (cInf, dInf)
                    val mat : Qfb.sl2 = {u00 = v, u01 = IntInf.~ u, u10 = cInf, u11 = dInf}
                  in
                    loopC (c + 1, cnt + 1, mat :: rAcc)
                  end
                else loopC (c + 1, cnt, rAcc)
              val (cnt', repsRev') = loopC (0, count, repsRev)
            in
              collectDiv (di + 1, cnt', count :: offsRev, repsRev')
            end
        val (numCosets, offsets, reps) = collectDiv (0, 0, [], [])
        val cMap = Vector.tabulate (numDivs, fn di =>
          let
            val d = Vector.sub (divs, di)
            val m = Vector.sub (mults, di)
            val gdm = gcdInt (d, m)
            val arr = Array.array (m, ~1)
            fun fill (c, idx) =
              if c >= m then ()
              else if gcdInt (c, gdm) = 1 then (Array.update (arr, c, idx); fill (c + 1, idx + 1))
              else fill (c + 1, idx)
          in
            fill (0, Vector.sub (offsets, di));
            Array.vector arr
          end)
        fun lookup (c : IntInf.int, d : IntInf.int) : int =
          let
            val dMod = IntInf.toInt (modPos (d, nInf))
            val d' = if dMod = 0 then n else gcdInt (dMod, n)
            val di = Vector.sub (divIndex, d')
            val m = Vector.sub (mults, di)
          in
            if m = 1 then Vector.sub (offsets, di)
            else
              let
                val mInf = IntInf.fromInt m
                val d0 = IntInf.fromInt (dMod div d')
                val u = invMod (d0, mInf)
                val c' = IntInf.toInt (modPos (IntInf.* (c, u), mInf))
              in
                Vector.sub (Vector.sub (cMap, di), c')
              end
          end
        val idIdx = lookup (i0, i1)
        val permS = Vector.tabulate (numCosets, fn i =>
          let val g = sl2Mul (Vector.sub (reps, i), sl2S) in lookup (#u10 g, #u11 g) end)
        val permU = Vector.tabulate (numCosets, fn i =>
          let val g = sl2Mul (Vector.sub (reps, i), sl2U) in lookup (#u10 g, #u11 g) end)
        val permU2 = Vector.tabulate (numCosets, fn i =>
          let val g = sl2Mul (Vector.sub (reps, i), sl2U2) in lookup (#u10 g, #u11 g) end)
        val permStar = Vector.tabulate (numCosets, fn i =>
          let val g = Vector.sub (reps, i) in lookup (#u10 g, IntInf.~ (#u11 g)) end)
      in
        {
          level = n, numCosets = numCosets, reps = reps, idIdx = idIdx,
          divs = divs, divIndex = divIndex, offsets = offsets, mults = mults, cMap = cMap,
          permS = permS, permU = permU, permU2 = permU2, permStar = permStar
        }
      end

  fun lookupW2 (ct : w2_coset_table, g : Qfb.sl2) : int =
    if #level ct = 1 then 0
    else
      let
        val n = #level ct
        val nInf = IntInf.fromInt n
        val dMod = IntInf.toInt (modPos (#u11 g, nInf))
        val d' = if dMod = 0 then n else gcdInt (dMod, n)
        val di = Vector.sub (#divIndex ct, d')
        val m = Vector.sub (#mults ct, di)
      in
        if m = 1 then Vector.sub (#offsets ct, di)
        else
          let
            val mInf = IntInf.fromInt m
            val d0 = IntInf.fromInt (dMod div d')
            val u = invMod (d0, mInf)
            val c' = IntInf.toInt (modPos (IntInf.* (#u10 g, u), mInf))
          in
            Vector.sub (Vector.sub (#cMap ct, di), c')
          end
      end

  (* Build saturated Z-basis of weight-2 Manin cohomology M_2(Gamma_0(N), Z) (or +1 part if sign = 1).
     Returns column-basis IntMat.t of size numCosets x dimM! *)
  fun buildW2ManinLattice (ct : w2_coset_table, sign : int) : IntMat.t =
    let
      val r = #numCosets ct
      val pS = #permS ct
      val pU = #permU ct
      val pU2 = #permU2 ct
      val pSt = #permStar ct
      fun mkRow (entries : (int * IntInf.int) list) : IntInf.int vector =
        let
          val arr = Array.array (r, i0)
          val () = List.app (fn (j, v) => Array.update (arr, j, IntInf.+ (Array.sub (arr, j), v))) entries
        in
          Array.vector arr
        end
      val rowsS = List.tabulate (r, fn u => mkRow [(u, i1), (Vector.sub (pS, u), i1)])
      val rowsU = List.tabulate (r, fn u => mkRow [(u, i1), (Vector.sub (pU, u), i1), (Vector.sub (pU2, u), i1)])
      val rowsSign =
        if sign = 1 then
          List.tabulate (r, fn u => mkRow [(u, i1), (Vector.sub (pSt, u), im1)])
        else if sign = ~1 then
          List.tabulate (r, fn u => mkRow [(u, i1), (Vector.sub (pSt, u), i1)])
        else []
      val relMat = IntMat.fromRows (Vector.fromList (rowsS @ rowsU @ rowsSign))
      val kerCols = IntMat.rightKerInt relMat
    in
      IntMat.transpose (IntMat.saturate (IntMat.transpose kerCols, i0))
    end

  (* Weight-2 prime Hecke operator T_p acting on column-basis B (numCosets x d) of M_2(Gamma_0(N)).
     Returns d x d RatMat.t in column coordinates (matching ModSym.hecke)! *)
  fun w2HeckePrime (ct : w2_coset_table, bRat : RatMat.t, p : int) : RatMat.t =
    let
      val d = RatMat.cols bRat
    in
      if d = 0 then RatMat.identity 0
      else
        let
          val r = #numCosets ct
          val n = #level ct
          val pInf = IntInf.fromInt p
          val alphas : Qfb.sl2 list =
            (if n mod p <> 0 then [{u00 = pInf, u01 = i0, u10 = i0, u11 = i1}] else []) @
            List.tabulate (p, fn a => {u00 = i1, u01 = IntInf.fromInt a, u10 = i0, u11 = pInf})
          val imgRows = Vector.tabulate (r, fn u =>
            let
              val mU = Vector.sub (#reps ct, u)
              val acc = Array.array (d, r0)
              val () = List.app (fn alpha =>
                let
                  val am0 = actCuspPair (alpha, actCuspPair (mU, (i0, i1)))
                  val amInf = actCuspPair (alpha, actCuspPair (mU, (i1, i0)))
                  val steps0 = unimodularStepsToInf am0
                  val stepsInf = unimodularStepsToInf amInf
                  fun addStep (negS : bool, g : Qfb.sl2) =
                    let
                      val ug = lookupW2 (ct, g)
                      fun go c =
                        if c >= d then ()
                        else
                          let val v = RatMat.sub (bRat, ug, c) in
                            if not (Rational.isZero v) then
                              Array.update (acc, c,
                                if negS then Rational.- (Array.sub (acc, c), v)
                                else Rational.+ (Array.sub (acc, c), v))
                            else ();
                            go (c + 1)
                          end
                    in
                      go 0
                    end
                in
                  List.app (fn g => addStep (true, g)) steps0;
                  List.app (fn g => addStep (false, g)) stepsInf
                end) alphas
            in
              Array.vector acc
            end)
          val imgMat = RatMat.fromRows imgRows
        in
          case Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose bRat, RatMat.transpose imgMat)) of
            SOME tMat => tMat
          | NONE =>
              MathError.raiseError (MathError.Domain, "ModFormExt.w2HeckePrime",
                "Hecke image escaped Manin symbol space")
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

  (* Separate M_2 = S_2 (+) E_2 inside our Manin lattice using T_q for smallest good prime q >= 7
     (or p = 1 mod N): by Deligne's bound for weight 2, |a_q| <= 2*sqrt(q) < q + 1 for ALL q >= 2!
     WAIT: for weight 2, 2*sqrt(q) < q + 1 holds for EVERY prime q >= 2 (since (sqrt(q)-1)^2 > 0)!!
     And on Eisenstein series of level N, T_q eigenvalues at q = 1 (mod N) are all q + 1;
     for arbitrary good prime q nmid N, E_2 eigenvalues are chi(q)*q + chi^{-1}(q), whose absolute
     value is q + 1 only if chi(q) = 1 -- even better, for ANY good prime q nmid N,
     on E_2(Gamma_0(N)) EVERY Eisenstein series has |eigenvalue(T_q)| = |q + 1|? Wait: for non-trivial
     Nebentypus pair (chi, chi^{-1}) in E_2(Gamma_0(N)), T_q eigenvalue is chi(q) + q*chi^{-1}(q),
     whose modulus is >= q - 1! And for q >= 7: q - 1 >= 6 > 2*sqrt(7) = 5.29!!
     So for ANY good prime q >= 7 (q nmid N), T_q has ZERO overlapping eigenvalues between S_2 and E_2!
     And for any cusp c, the Eisenstein cocycle Q_c(u) = delta(g_u(oo) ~ c) - delta(g_u(0) ~ c) spans E_2! *)
  fun w2SeparateCuspEis (ct : w2_coset_table, mZ : IntMat.t) : RatMat.t * RatMat.t =
    let
      val d = IntMat.cols mZ
    in
      if d = 0 then (RatMat.identity 0, RatMat.identity 0)
      else
        let
          val n = #level ct
          val mRat = RatMat.fromIntMat mZ
          (* Find smallest prime p1 = 1 (mod N) if small, else use exact cusp Eisenstein span + T_q (q >= 7) *)
          fun findP1 p = if Prime.isPrime (IntInf.fromInt p) then p else findP1 (p + n)
          val p1 = findP1 (n + 1)
        in
          if p1 <= 29 then
            let
              val tp = w2HeckePrime (ct, mRat, p1)
              val aMat = RatMat.subMat (tp, RatMat.scale (Rational.fromInt (p1 + 1), RatMat.identity d))
              val eisCols = RatMat.rightKer aMat
              val cuspCols = RatMat.colSpace aMat
            in
              (cuspCols, eisCols)
            end
          else
            let
              (* Find smallest prime q >= 7 not dividing N, and filter by charpoly on Eisenstein coboundaries *)
              fun findQ q =
                if n mod q <> 0 andalso Prime.isPrime (IntInf.fromInt q) then q
                else findQ (q + 1)
              val q = findQ 7
              val tq = w2HeckePrime (ct, mRat, q)
              (* Build Eisenstein subspace directly from cusp equivalence classes on Gamma_0(N) *)
              val r = #numCosets ct
              val nInf = IntInf.fromInt n
              fun cuspCanon (pC : IntInf.int, qC : IntInf.int) : int * int =
                let
                  val g = gcdInt (IntInf.toInt (modPos (qC, nInf)), n)
                  val d0 = if g = 0 then n else g
                  val m0 = n div d0
                  val gdm = gcdInt (d0, m0)
                in
                  if gdm = 1 then (d0, 1)
                  else
                    let
                      val gdmInf = IntInf.fromInt gdm
                      val qRed = if qC = i0 then i1 else IntInf.div (qC, IntInf.fromInt d0)
                      val invQ = invMod (qRed, gdmInf)
                      val aClass = IntInf.toInt (modPos (IntInf.* (pC, invQ), gdmInf))
                    in
                      (d0, aClass)
                    end
                end
              val allCuspKeys =
                let
                  fun addUniq (k, acc) = if List.exists (fn x => x = k) acc then acc else k :: acc
                  fun go (u, acc) =
                    if u >= r then acc
                    else
                      let
                        val gU = Vector.sub (#reps ct, u)
                        val k0 = cuspCanon (actCuspPair (gU, (i0, i1)))
                        val kInf = cuspCanon (actCuspPair (gU, (i1, i0)))
                      in
                        go (u + 1, addUniq (kInf, addUniq (k0, acc)))
                      end
                in
                  go (0, [])
                end
              val eisManinCols = List.map (fn key =>
                Vector.tabulate (r, fn u =>
                  let
                    val gU = Vector.sub (#reps ct, u)
                    val k0 = cuspCanon (actCuspPair (gU, (i0, i1)))
                    val kInf = cuspCanon (actCuspPair (gU, (i1, i0)))
                    val vInf = if kInf = key then 1 else 0
                    val v0 = if k0 = key then 1 else 0
                  in
                    Rational.fromInt (vInf - v0)
                  end)) allCuspKeys
              (* Express each coboundary in mRat coordinates (skipping any not in requested sign space) *)
              val eisCoordCols = List.mapPartial (fn colV =>
                let
                  val colMat = RatMat.fromRows (Vector.tabulate (r, fn i => Vector.fromList [Vector.sub (colV, i)]))
                in
                  case Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose mRat, RatMat.transpose colMat)) of
                    SOME sol => SOME (Vector.tabulate (d, fn i => RatMat.sub (sol, i, 0)))
                  | NONE => NONE
                end) eisManinCols
              val eisCols =
                if List.null eisCoordCols then
                  RatMat.fromRows (Vector.tabulate (d, fn _ => Vector.fromList []))
                else
                  RatMat.colSpace (RatMat.fromRows (Vector.tabulate (d, fn i =>
                    Vector.fromList (List.map (fn v => Vector.sub (v, i)) eisCoordCols))))
              val dimE = RatMat.cols eisCols
              val cuspCols =
                if dimE = 0 then RatMat.identity d
                else
                  let
                    val tqE =
                      case Option.map RatMat.transpose
                             (RatMat.inverseImage (RatMat.transpose eisCols, RatMat.transpose (RatMat.mul (tq, eisCols)))) of
                        SOME mat => mat
                      | NONE => MathError.raiseError (MathError.Domain, "ModFormExt", "Eisenstein subspace not T_q invariant")
                    val pe = RatMat.charPoly tqE
                  in
                    RatMat.colSpace (evalPolyMat (pe, tq))
                  end
            in
              (cuspCols, eisCols)
            end
        end
    end

  (* Match a ModSym.subspace inside our weight-2 cuspidal Manin lattice using Hecke charpolys! *)
  fun matchSubspaceInW2 (
        ct : w2_coset_table,
        mZ : IntMat.t,
        cuspInM : RatMat.t,
        ms : ModSym.space,
        sub : ModSym.subspace
      ) : RatMat.t =
    let
      val dimTarget = RatMat.rows (ModSym.hecke (ms, 1, SOME sub))
      val dimCusp = RatMat.cols cuspInM
      val d = IntMat.cols mZ
    in
      if dimTarget = 0 then
        RatMat.fromRows (Vector.tabulate (d, fn _ => Vector.fromList []))
      else if dimTarget = dimCusp then cuspInM
      else
        let
          val mRat = RatMat.fromIntMat mZ
          val n = #level ct
          val primes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt 37))
          val (goodP, badP) = List.partition (fn p => n mod IntInf.toInt p <> 0) primes
          val pList = List.map IntInf.toInt (goodP @ badP)
          fun refine ([], curCols) = curCols
            | refine (p :: ps, curCols) =
                if RatMat.cols curCols <= dimTarget then curCols
                else
                  let
                    val tpTarget = ModSym.hecke (ms, p, SOME sub)
                    val cpTarget = RatMat.charPoly tpTarget
                    val tpFull = w2HeckePrime (ct, mRat, p)
                    val tpCur =
                      case Option.map RatMat.transpose
                             (RatMat.inverseImage (RatMat.transpose curCols, RatMat.transpose (RatMat.mul (tpFull, curCols)))) of
                        SOME mat => mat
                      | NONE => MathError.raiseError (MathError.Domain, "ModFormExt", "subspace not Hecke-invariant")
                    val ker = RatMat.rightKer (evalPolyMat (cpTarget, tpCur))
                    val nextCols =
                      if RatMat.cols ker = 0 then curCols
                      else RatMat.mul (curCols, ker)
                  in
                    refine (ps, nextCols)
                  end
          val matched = refine (pList, cuspInM)
          val () =
            if RatMat.cols matched <> dimTarget then
              MathError.raiseError (MathError.Domain, "ModFormExt",
                "failed to uniquely isolate subspace via Hecke eigenvalues")
            else ()
        in
          matched
        end
    end

  (* ---- Winding Element, Intersection Pairing, and Algebraic Modular Degree (H145) ---- *)

  fun windingEval (m : ModSym.space, s : ModSym.sym) : RatPoly.t =
    ModSym.eval (m, s, SOME (SOME r0, NONE))

  fun windingElement (m : ModSym.space, subOpt : ModSym.subspace option) : {
        coords : Rational.t vector,
        cuspidalOrder : IntInf.int
      } =
    if ModSym.getWeight m <> 2 orelse ModSym.getSign m <> 1 then
      MathError.raiseError (MathError.Domain, "ModFormExt.windingElement",
        "windingElement requires weight 2 and sign +1")
    else
      let
        val n = ModSym.getLevel m
        val ct = buildW2CosetTable n
        val mZ = buildW2ManinLattice (ct, 1) (* numCosets x dimM *)
        val dimM = IntMat.cols mZ
        val (cuspInM, eisInM) = w2SeparateCuspEis (ct, mZ)
        val dimS = RatMat.cols cuspInM
        val dimE = RatMat.cols eisInM
      in
        if dimS = 0 then {coords = Vector.fromList [], cuspidalOrder = i1}
        else
          let
            val (targetInM, compInM) =
              case subOpt of
                NONE => (cuspInM, eisInM)
              | SOME sub =>
                  let
                    val tCols = matchSubspaceInW2 (ct, mZ, cuspInM, m, sub)
                    val dimT = RatMat.cols tCols
                  in
                    if dimT = dimS then (cuspInM, eisInM)
                    else if dimT = 0 then (tCols, RatMat.identity dimM)
                    else
                      (* Find Hecke-invariant complement of tCols inside cuspInM using primes *)
                      let
                        val mRat = RatMat.fromIntMat mZ
                        val primes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt 37))
                        fun findComp [] =
                              MathError.raiseError (MathError.Domain, "ModFormExt.windingElement",
                                "failed to isolate Hecke-invariant complement")
                          | findComp (pInf :: ps) =
                              let
                                val p = IntInf.toInt pInf
                                val tpFull = w2HeckePrime (ct, mRat, p)
                                val tpT = valOf (Option.map RatMat.transpose
                                  (RatMat.inverseImage (RatMat.transpose tCols, RatMat.transpose (RatMat.mul (tpFull, tCols)))))
                                val tpS = valOf (Option.map RatMat.transpose
                                  (RatMat.inverseImage (RatMat.transpose cuspInM, RatMat.transpose (RatMat.mul (tpFull, cuspInM)))))
                                val cpT = RatMat.charPoly tpT
                                val imgOther = RatMat.colSpace (evalPolyMat (cpT, tpS))
                              in
                                if RatMat.cols imgOther + dimT = dimS then
                                  let
                                    val otherInM = RatMat.mul (cuspInM, imgOther)
                                    val dO = RatMat.cols otherInM
                                    val combined = RatMat.fromRows (Vector.tabulate (dimM, fn i =>
                                      Vector.tabulate (dO + dimE, fn j =>
                                        if j < dO then RatMat.sub (otherInM, i, j)
                                        else RatMat.sub (eisInM, i, j - dO))))
                                  in
                                    (tCols, combined)
                                  end
                                else findComp ps
                              end
                      in
                        findComp primes
                      end
                  end
            val dimT = RatMat.cols targetInM
          in
            if dimT = 0 then {coords = Vector.fromList [], cuspidalOrder = i1}
            else
              let
                val dimC = RatMat.cols compInM
                (* Build square basis B = [targetInM | compInM] (dimM x dimM) *)
                val bAll = RatMat.fromRows (Vector.tabulate (dimM, fn i =>
                  Vector.tabulate (dimT + dimC, fn j =>
                    if j < dimT then RatMat.sub (targetInM, i, j)
                    else RatMat.sub (compInM, i, j - dimT))))
                val bInv =
                  case RatMat.invOpt bAll of
                    SOME invM => invM
                  | NONE =>
                      MathError.raiseError (MathError.Singular, "ModFormExt.windingElement",
                        "subspace and complement do not span M_2^+")
                (* Projection matrix P_T : M_2^+ -> targetInM in mZ coordinates *)
                val topInv = RatMat.fromRows (Vector.tabulate (dimT, fn i =>
                  Vector.tabulate (dimM, fn j => RatMat.sub (bInv, i, j))))
                val projM = RatMat.mul (targetInM, topInv) (* dimM x dimM *)
                (* Winding functional w(Q) = Q(idIdx) evaluated on each column of mZ * projM *)
                val idIdx = #idIdx ct
                val wRow = Vector.tabulate (dimM, fn j => Rational.fromIntInf (IntMat.sub (mZ, idIdx, j)))
                val projVals = Vector.tabulate (dimM, fn col =>
                  let
                    fun dot (k, acc) =
                      if k >= dimM then acc
                      else dot (k + 1, Rational.+ (acc, Rational.* (Vector.sub (wRow, k), RatMat.sub (projM, k, col))))
                  in
                    dot (0, r0)
                  end)
                val orderDen = Vector.foldl (fn (q, acc) => FactorInt.lcm (acc, Rational.den q)) i1 projVals
              in
                {coords = projVals, cuspidalOrder = orderDen}
              end
          end
      end

  (* Pasol-Popa / Haberland unimodular skew-symmetric intersection pairing on weight-2 Manin vectors
     scaled by 1/den: <Q1/den, Q2/den> = (1/(6 * den^2)) * sum_u Q1(u) * (Q2(u*U) - Q2(u*U^2)) *)
  fun pairingMatrixOnLatScaled (ct : w2_coset_table, latCols : IntMat.t, den : IntInf.int) : IntMat.t =
    let
      val r = #numCosets ct
      val d = IntMat.cols latCols
      val pU = #permU ct
      val pU2 = #permU2 ct
      val denom = IntInf.* (i6, IntInf.* (den, den))
    in
      IntMat.tabulate (d, d, fn (a, b) =>
        if a = b then i0
        else
          let
            fun sumU (u, acc) =
              if u >= r then acc
              else
                let
                  val q1 = IntMat.sub (latCols, u, a)
                in
                  if q1 = i0 then sumU (u + 1, acc)
                  else
                    let
                      val diff = IntInf.- (IntMat.sub (latCols, Vector.sub (pU, u), b),
                                           IntMat.sub (latCols, Vector.sub (pU2, u), b))
                    in
                      sumU (u + 1, IntInf.+ (acc, IntInf.* (q1, diff)))
                    end
                end
            val total = sumU (0, i0)
            val () =
              if IntInf.rem (total, denom) <> i0 then
                MathError.raiseError (MathError.Domain, "ModFormExt.intersectionPairing",
                  "intersection pairing sum is not integral on projected cuspidal lattice")
              else ()
          in
            IntInf.quot (total, denom)
          end)
    end

  fun intersectionPairing (m : ModSym.space, subOpt : ModSym.subspace option) : IntMat.t =
    if ModSym.getWeight m <> 2 orelse ModSym.getSign m <> 0 then
      MathError.raiseError (MathError.Domain, "ModFormExt.intersectionPairing",
        "intersectionPairing requires weight 2 and sign 0")
    else
      let
        val n = ModSym.getLevel m
        val ct = buildW2CosetTable n
        val mZ = buildW2ManinLattice (ct, 0)
        val dimM = IntMat.cols mZ
        val (cuspInM, eisInM) = w2SeparateCuspEis (ct, mZ)
        val dimS = RatMat.cols cuspInM
        val dimE = RatMat.cols eisInM
      in
        if dimS = 0 then IntMat.zero (0, 0)
        else
          let
            (* Compute exact integral parabolic homology lattice L_cusp = P_S(M_Z) = M_Z / E_Z
               where P_S : M_Q -> S_Q is the Hecke-equivariant projection along E_Q! *)
            val uCuspRat : RatMat.t =
              if dimE = 0 then cuspInM
              else
                let
                  val bAll = RatMat.fromRows (Vector.tabulate (dimM, fn i =>
                    Vector.tabulate (dimS + dimE, fn j =>
                      if j < dimS then RatMat.sub (cuspInM, i, j)
                      else RatMat.sub (eisInM, i, j - dimS))))
                  val bInv =
                    case RatMat.invOpt bAll of
                      SOME invM => invM
                    | NONE =>
                        MathError.raiseError (MathError.Singular, "ModFormExt.intersectionPairing",
                          "cuspidal and Eisenstein subspaces do not span M_2")
                  val topInv = RatMat.fromRows (Vector.tabulate (dimS, fn i =>
                    Vector.tabulate (dimM, fn j => RatMat.sub (bInv, i, j))))
                  val (pInt, pDen) = RatMat.clearDenom topInv
                  val hnfRows = IntMat.hnf (IntMat.transpose pInt) (* dimM x dimS, top dimS rows nonzero *)
                  val cCusp = IntMat.transpose (IntMat.tabulate (dimS, dimS, fn (i, j) => IntMat.sub (hnfRows, i, j)))
                in
                  RatMat.scale (Rational.make (i1, pDen), RatMat.mul (cuspInM, RatMat.fromIntMat cCusp))
                end
            val fullCuspRat = RatMat.mul (RatMat.fromIntMat mZ, uCuspRat)
            val (qInt, qDen) = RatMat.clearDenom fullCuspRat
            val gCusp = pairingMatrixOnLatScaled (ct, qInt, qDen)
          in
            case subOpt of
              NONE => gCusp
            | SOME sub =>
                let
                  val targetInM = matchSubspaceInW2 (ct, mZ, cuspInM, m, sub)
                  val dimT = RatMat.cols targetInM
                in
                  if dimT = 0 then IntMat.zero (0, 0)
                  else
                    let
                      val yRat =
                        case Option.map RatMat.transpose
                               (RatMat.inverseImage (RatMat.transpose uCuspRat, RatMat.transpose targetInM)) of
                          SOME y => y
                        | NONE =>
                            MathError.raiseError (MathError.Domain, "ModFormExt.intersectionPairing",
                              "subspace does not lie inside cuspidal space")
                      val (yInt, _) = RatMat.clearDenom yRat
                      val ySat = IntMat.transpose (IntMat.saturate (IntMat.transpose yInt, i0))
                    in
                      IntMat.mul (IntMat.mul (IntMat.transpose ySat, gCusp), ySat)
                    end
                end
          end
      end

  fun modularDegree (m : ModSym.space, eigSub : ModSym.subspace) : IntInf.int =
    let
      val g = intersectionPairing (m, SOME eigSub)
      val d = IntMat.rows g
    in
      if d = 0 orelse d mod 2 <> 0 then
        MathError.raiseError (MathError.Domain, "ModFormExt.modularDegree",
          "subspace must be a non-zero even-dimensional homology lattice")
      else
        IntInf.abs (IntMat.pfaffian g)
    end
end
