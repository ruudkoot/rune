(* Dokchitser-Dokchitser local Weil-Deligne representations `(W_{Q_p}, rho, N)`
   of `Gal(Q_p-bar / Q_p)`: unramified, tame, and wild 1D characters, principal
   series, Steinberg/special representations, dihedral/supercuspidal quadratic
   inductions, finite local Galois representations, tensor/dual/twist/det and
   Frobenius semisimplification, Artin and Swan conductors, local Euler factors,
   and Deligne local root numbers and epsilon factors.

   Implements: LOCAL_GAL_REP *)

structure LocalGalRep :> LOCAL_GAL_REP =
struct
  type inertia_invariants = {
    inertiaDim : int,
    monodromyKerDim : int,
    frobEigenvalues : ComplexBall.t list
  }

  datatype scalar =
      SRat of Rational.t
    | SCyc of Rational.t
    | SBall of ComplexBall.t

  type char1d_data = {
    frobVal : scalar,
    unitCond : int,
    unitModOpt : (ZnStar.group * ZnStar.dchar) option
  }

  type induced_quad_data = {
    quadField : LocalField.field,
    frobVal : scalar,
    condExp : int,
    unitPhase : PadicExt.elt -> Rational.t
  }

  type galois_rep_data = {
    localField : LocalField.field,
    dim : int,
    traceVals : Rational.t vector,
    frobValsOpt : ComplexBall.t list option
  }

  type unram_mat_data = {
    frobMat : ComplexBall.t vector vector,
    monoMat : ComplexBall.t vector vector
  }

  datatype block =
      BChar of char1d_data
    | BSpecial of {n : int, baseChar : char1d_data}
    | BInducedQuad of induced_quad_data
    | BGalois of galois_rep_data
    | BUnramMat of unram_mat_data

  type rep = {
    p : IntInf.int,
    blocks : block list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val internalPrec : int = 128

  (* ---- Small helpers ---- *)

  fun checkPrime (oper : string, p : IntInf.int) : unit =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, oper, "modulus must be a prime integer")
    else ()

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in go (IntInf.* (base, base), k div 2, acc') end
    in
      go (b, e, oneI)
    end

  fun fracPartRat (r : Rational.t) : Rational.t =
    let
      val n = Rational.num r
      val d = Rational.den r
    in
      Rational.make (IntInf.mod (n, d), d)
    end

  fun evalScalar (prec : int) (s : scalar) : ComplexBall.t =
    case s of
      SRat q => ComplexBall.fromRational prec q
    | SCyc r =>
        let
          val fr = fracPartRat r
        in
          if Rational.isZero fr then ComplexBall.one
          else if Rational.compare (fr, Rational.make (oneI, twoI)) = EQUAL then
            ComplexBall.fromInt (~1)
          else if Rational.compare (fr, Rational.make (oneI, IntInf.fromInt 4)) = EQUAL then
            ComplexBall.i
          else if Rational.compare (fr, Rational.make (IntInf.fromInt 3, IntInf.fromInt 4)) = EQUAL then
            ComplexBall.neg ComplexBall.i
          else
            ComplexElem.expPiI prec (ComplexBall.fromRational prec (Rational.* (Rational.fromInt 2, fr)))
        end
    | SBall b => b

  fun scalarToRatOpt (s : scalar) : Rational.t option =
    case s of
      SRat q => SOME q
    | SCyc r =>
        let val fr = fracPartRat r
        in
          if Rational.isZero fr then SOME Rational.one
          else if Rational.compare (fr, Rational.make (oneI, twoI)) = EQUAL then
            SOME (Rational.fromInt (~1))
          else NONE
        end
    | SBall b =>
        if ComplexBall.isExact b andalso ComplexBall.isReal b then
          let
            val reB = ComplexBall.re b
          in
            if RealBall.isZero reB then SOME Rational.zero
            else
              case BigFloat.toManExp (RealBall.mid reB) of
                NONE => NONE
              | SOME {man, exp} =>
                  if IntInf.>= (exp, zeroI) andalso IntInf.<= (exp, IntInf.fromInt 1024) then
                    SOME (Rational.fromIntInf (IntInf.* (man, powInf (twoI, IntInf.toInt exp))))
                  else if IntInf.< (exp, zeroI) andalso IntInf.>= (exp, IntInf.fromInt (~1024)) then
                    SOME (Rational.make (man, powInf (twoI, IntInf.toInt (IntInf.~ exp))))
                  else NONE
          end
        else NONE

  fun scalarMul (a : scalar, b : scalar) : scalar =
    case (a, b) of
      (SRat x, SRat y) => SRat (Rational.* (x, y))
    | (SCyc x, SCyc y) => SCyc (fracPartRat (Rational.+ (x, y)))
    | (SRat x, SCyc y) =>
        if Rational.compare (x, Rational.one) = EQUAL then SCyc y
        else if Rational.compare (x, Rational.fromInt (~1)) = EQUAL then
          SCyc (fracPartRat (Rational.+ (y, Rational.make (oneI, twoI))))
        else SBall (ComplexBall.mul internalPrec (evalScalar internalPrec a, evalScalar internalPrec b))
    | (SCyc _, SRat _) => scalarMul (b, a)
    | _ => SBall (ComplexBall.mul internalPrec (evalScalar internalPrec a, evalScalar internalPrec b))

  fun scalarInv (a : scalar) : scalar =
    case a of
      SRat x => SRat (Rational.inv x)
    | SCyc r => SCyc (fracPartRat (Rational.~ r))
    | SBall b => SBall (ComplexBall.inv internalPrec b)

  fun scalarPowInt (a : scalar, n : int) : scalar =
    if n = 0 then SRat Rational.one
    else if n < 0 then scalarPowInt (scalarInv a, ~n)
    else
      case a of
        SRat x =>
          let
            fun go (bs, k, acc) =
              if k <= 0 then acc
              else go (Rational.* (bs, bs), k div 2, if k mod 2 = 1 then Rational.* (acc, bs) else acc)
          in
            SRat (go (x, n, Rational.one))
          end
      | SCyc r => SCyc (fracPartRat (Rational.* (Rational.fromInt n, r)))
      | SBall b => SBall (ComplexBall.powInt internalPrec (b, IntInf.fromInt n))

  fun scalarIsZero (s : scalar) : bool =
    case s of
      SRat q => Rational.isZero q
    | SCyc _ => false
    | SBall b => ComplexBall.containsZero b

  fun pPowerRat (p : IntInf.int, k : int) : Rational.t =
    if k >= 0 then Rational.fromIntInf (powInf (p, k))
    else Rational.make (oneI, powInf (p, ~k))

  (* ---- Char1D helpers ---- *)

  fun makeChar1D (p : IntInf.int, frob : scalar, modOpt : (ZnStar.group * ZnStar.dchar) option)
        : char1d_data =
    case modOpt of
      NONE => {frobVal = frob, unitCond = 0, unitModOpt = NONE}
    | SOME (g, chi) =>
        let
          val (g0, chi0) = ZnStar.charToPrimitive (g, chi)
          val m0 = ZnStar.modulus g0
        in
          if m0 = oneI then
            {frobVal = frob, unitCond = 0, unitModOpt = NONE}
          else
            case MathBits.valuation (m0, p) of
              SOME (c, u) =>
                if u <> oneI then
                  MathError.raiseError (MathError.Domain, "LocalGalRep.localChar",
                    "character modulus must be a power of p")
                else
                  {frobVal = frob, unitCond = c, unitModOpt = SOME (g0, chi0)}
            | NONE =>
                MathError.raiseError (MathError.Domain, "LocalGalRep.localChar",
                  "character modulus must be a power of p")
        end

  fun charMul (p : IntInf.int, c1 : char1d_data, c2 : char1d_data) : char1d_data =
    let
      val fOut = scalarMul (#frobVal c1, #frobVal c2)
    in
      case (#unitModOpt c1, #unitModOpt c2) of
        (NONE, opt2) => {frobVal = fOut, unitCond = #unitCond c2, unitModOpt = opt2}
      | (opt1, NONE) => {frobVal = fOut, unitCond = #unitCond c1, unitModOpt = opt1}
      | (SOME (g1, chi1), SOME (g2, chi2)) =>
          let
            val maxC = Int.max (#unitCond c1, #unitCond c2)
            val m = powInf (p, maxC)
            val (gM, ch1M) = ZnStar.charInduce (g1, chi1, m)
            val (_, ch2M) = ZnStar.charInduce (g2, chi2, m)
            val prod = ZnStar.charMul (gM, ch1M, ch2M)
          in
            makeChar1D (p, fOut, SOME (gM, prod))
          end
    end

  fun charInv (p : IntInf.int, c : char1d_data) : char1d_data =
    let
      val fOut = scalarInv (#frobVal c)
    in
      case #unitModOpt c of
        NONE => {frobVal = fOut, unitCond = 0, unitModOpt = NONE}
      | SOME (g, chi) => makeChar1D (p, fOut, SOME (g, ZnStar.charConj (g, chi)))
    end

  fun charPow (p : IntInf.int, c : char1d_data, n : int) : char1d_data =
    let
      val fOut = scalarPowInt (#frobVal c, n)
    in
      case #unitModOpt c of
        NONE => {frobVal = fOut, unitCond = 0, unitModOpt = NONE}
      | SOME (g, chi) => makeChar1D (p, fOut, SOME (g, ZnStar.charPow (g, chi, IntInf.fromInt n)))
    end

  fun charTwistNorm (p : IntInf.int, c : char1d_data, k : int) : char1d_data =
    {
      frobVal = scalarMul (#frobVal c, SRat (pPowerRat (p, ~k))),
      unitCond = #unitCond c,
      unitModOpt = #unitModOpt c
    }

  fun charEvalNegOne (c : char1d_data) : scalar =
    case #unitModOpt c of
      NONE => SRat Rational.one
    | SOME (g, chi) =>
        if ZnStar.charIsOdd (g, chi) then SRat (Rational.fromInt (~1))
        else SRat Rational.one

  (* Evaluate Deligne epsilon(chi, psi_p, dx) for 1D character chi *)
  fun charEpsilon (prec : int, p : IntInf.int, c : char1d_data) : ComplexBall.t =
    case #unitModOpt c of
      NONE => ComplexBall.one
    | SOME (g, chi) =>
        let
          val cond = #unitCond c
          val chiP = evalScalar prec (#frobVal c)
          val chiPPow = ComplexBall.powInt prec (chiP, IntInf.fromInt cond)
          val chiInv = ZnStar.charConj (g, chi)
          val gauss = ZnStar.charGauss prec (g, chiInv, IntInf.fromInt (~1))
        in
          ComplexBall.mul prec (chiPPow, gauss)
        end

  (* ---- Quadratic character eta_E of a quadratic local field E / Q_p ---- *)

  fun quadCharacterOfField (quadF : LocalField.field) : char1d_data =
    let
      val p = LocalField.prime quadF
      val qp = Padic.makeField p
      val tw = LocalField.tower quadF
      val e = LocalField.ramIndex quadF
    in
      if e = 1 then
        (* Unramified quadratic: eta_E(p) = -1, trivial on Z_p^* *)
        {frobVal = SRat (Rational.fromInt (~1)), unitCond = 0, unitModOpt = NONE}
      else
        let
          val condE = LocalField.discVal quadF
          val modP = powInf (p, condE)
          val g = ZnStar.init modP
          val abG = ZnStar.abelianGroup g
          val invs = AbelianGroup.invariants abG
          val gens = ZnStar.gens g
          val exps = ListPair.map (fn (genI, dI) =>
            let
              val gPadic = Padic.fromInt (qp, genI, condE + 4)
            in
              if PadicExt.isLocalNorm (tw, gPadic) then zeroI
              else IntInf.quot (dI, twoI)
            end) (gens, invs)
          val unitChar = ZnStar.charFromVec (g, exps)
          val pNorm = PadicExt.isLocalNorm (tw, Padic.fromInt (qp, p, condE + 4))
          val frobEta = if pNorm then SRat Rational.one else SRat (Rational.fromInt (~1))
        in
          makeChar1D (p, frobEta, SOME (g, unitChar))
        end
    end

  (* Restriction of character chi on E^* to Q_p^* as a char1d_data *)
  fun restrictQuadCharToQp (iq : induced_quad_data) : char1d_data =
    let
      val quadF = #quadField iq
      val p = LocalField.prime quadF
      val qp = Padic.makeField p
      val tw = LocalField.tower quadF
      val e = LocalField.ramIndex quadF
      val c = #condExp iq
      val uPhase = #unitPhase iq
      (* p = pi_E^e * w_p where w_p is a unit in O_E^* *)
      val piE = PadicExt.uniformizer tw
      val pInE = PadicExt.fromInt (tw, p)
      val wP = PadicExt.divF (tw, pInE, PadicExt.pow (tw, piE, IntInf.fromInt e))
      val frobRest = scalarMul (scalarPowInt (#frobVal iq, e), SCyc (uPhase wP))
    in
      if c = 0 then
        {frobVal = frobRest, unitCond = 0, unitModOpt = NONE}
      else
        let
          val cQp = (c + e - 1) div e
          val modP = powInf (p, cQp)
          val g = ZnStar.init modP
          val abG = ZnStar.abelianGroup g
          val invs = AbelianGroup.invariants abG
          val gens = ZnStar.gens g
          val exps = ListPair.map (fn (genI, dI) =>
            let
              val gElt = PadicExt.fromInt (tw, genI)
              val phase = fracPartRat (uPhase gElt)
              (* phase = k / dI -> k = phase * dI *)
              val kRat = Rational.* (phase, Rational.fromIntInf dI)
            in
              IntInf.mod (IntInf.quot (Rational.num kRat, Rational.den kRat), dI)
            end) (gens, invs)
          val _ = qp
        in
          makeChar1D (p, frobRest, SOME (g, ZnStar.charFromVec (g, exps)))
        end
    end

  (* Compute Deligne epsilon(Ind_{E/Q_p}(chi), psi_p, dx) for quadratic E / Q_p *)
  fun inducedQuadEpsilon (prec : int, iq : induced_quad_data) : ComplexBall.t =
    let
      val quadF = #quadField iq
      val p = LocalField.prime quadF
      val qp = Padic.makeField p
      val tw = LocalField.tower quadF
      val e = LocalField.ramIndex quadF
      val f = LocalField.inertiaDeg quadF
      val d0 = LocalField.differentVal quadF
      val c = #condExp iq
      val qE = powInf (p, f)
      val etaE = quadCharacterOfField quadF
      val epsEta = charEpsilon (prec, p, etaE)
      val discE = LocalField.discVal quadF
      (* Langlands lambda(E/Q_p, psi_p) = w(eta_E) = eps(eta_E) / p^{discE / 2} *)
      val pDiscSqrt = RealElem.pow prec (RealBall.fromIntInf p,
                        RealBall.fromRational prec (Rational.make (IntInf.fromInt discE, twoI)))
      val lambda = ComplexBall.divide prec (epsEta, ComplexBall.fromRealBall pDiscSqrt)

      val qED0Sqrt = RealElem.pow prec (RealBall.fromIntInf qE,
                       RealBall.fromRational prec (Rational.make (IntInf.fromInt d0, twoI)))
      val chiPi = evalScalar prec (#frobVal iq)
    in
      if c = 0 then
        let
          val epsChi = ComplexBall.mul prec (
            ComplexBall.fromRealBall qED0Sqrt,
            ComplexBall.powInt prec (chiPi, IntInf.fromInt d0))
        in
          ComplexBall.mul prec (lambda, epsChi)
        end
      else
        (* Enumerate all units u in (O_E / pi_E^c O_E)^* *)
        let
          val pInt = IntInf.toInt p
          val workP = Int.max (PadicExt.defaultPrec tw, c + d0 + 6)
          val piNeg = PadicExt.pow (tw, PadicExt.changePrec (tw, PadicExt.uniformizer tw, workP),
                                    IntInf.fromInt (~(c + d0)))

          (* p-adic fractional part {z}_p in Q cap [0, 1) *)
          fun padicFracPart (z : Padic.t) : Rational.t =
            if Padic.isZero z orelse Padic.valuation z >= 0 then Rational.zero
            else
              let
                val m = ~(Padic.valuation z)
                val zTrunc = Padic.changePrec (qp, z, Int.min (m, Padic.relPrec z))
                val r = Padic.lift (qp, zTrunc)
              in
                fracPartRat r
              end

          (* Coordinate bounds: for 0 <= i < e, coeff c_i mod p^{m_i(c)} where m_i(c) = ceil((c - i)/e) *)
          fun mBound i = Int.max (0, (c - i + e - 1) div e)
          val ranges = Vector.tabulate (e * f, fn idx =>
            let val mi = mBound (idx div f)
            in if mi = 0 then 1 else IntInf.toInt (powInf (p, mi)) end)

          fun isUnitCoords (coords : IntInf.int vector) : bool =
            let
              fun anyNz j =
                if j >= f then false
                else if IntInf.rem (Vector.sub (coords, j), p) <> zeroI then true
                else anyNz (j + 1)
            in
              anyNz 0
            end

          val uPhase = #unitPhase iq
          fun sumUnits (pos : int, curRev : IntInf.int list, acc : ComplexBall.t) : ComplexBall.t =
            if pos >= e * f then
              let
                val flat = Vector.fromList (List.rev curRev)
              in
                if not (isUnitCoords flat) then acc
                else
                  let
                    val mat = Vector.tabulate (e, fn i =>
                      Vector.tabulate (f, fn j => Vector.sub (flat, i * f + j)))
                    val uElt = PadicExt.fromTowerCoeffs (tw, mat, workP)
                    val chiPhase = Rational.~ (uPhase uElt)
                    val trVal = PadicExt.trace (tw, PadicExt.mul (tw, piNeg, uElt))
                    val psiPhase = Rational.~ (padicFracPart trVal)
                    val totPhase = fracPartRat (Rational.+ (chiPhase, psiPhase))
                    val term = evalScalar prec (SCyc totPhase)
                  in
                    ComplexBall.add prec (acc, term)
                  end
              end
            else
              let
                val lim = Vector.sub (ranges, pos)
                fun loop (v, sAcc) =
                  if v >= lim then sAcc
                  else loop (v + 1, sumUnits (pos + 1, IntInf.fromInt v :: curRev, sAcc))
              in
                loop (0, acc)
              end

          val gaussSum = sumUnits (0, [], ComplexBall.zero)
          val pref = ComplexBall.mul prec (
            ComplexBall.fromRealBall qED0Sqrt,
            ComplexBall.powInt prec (chiPi, IntInf.fromInt (c + d0)))
          val epsChi = ComplexBall.mul prec (pref, gaussSum)
          val _ = pInt
        in
          ComplexBall.mul prec (lambda, epsChi)
        end
    end

  (* ---- Unramified matrix helpers ---- *)

  fun matDim (m : ComplexBall.t vector vector) : int = Vector.length m

  fun checkSquareMat (oper : string, m : ComplexBall.t vector vector) : int =
    let
      val n = Vector.length m
    in
      if n = 0 orelse not (Vector.all (fn row => Vector.length row = n) m) then
        MathError.raiseError (MathError.DimensionMismatch, oper,
          "matrix must be nonempty and square")
      else n
    end

  fun ballMatMul (prec : int, a : ComplexBall.t vector vector, b : ComplexBall.t vector vector)
        : ComplexBall.t vector vector =
    let
      val n = Vector.length a
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j =>
          let
            fun go (k, acc) =
              if k >= n then acc
              else
                go (k + 1, ComplexBall.add prec (acc,
                  ComplexBall.mul prec (Vector.sub (Vector.sub (a, i), k),
                                        Vector.sub (Vector.sub (b, k), j))))
          in
            go (0, ComplexBall.zero)
          end))
    end

  fun ballMatEqOverlap (a : ComplexBall.t vector vector, b : ComplexBall.t vector vector) : bool =
    let
      val n = Vector.length a
    in
      Vector.length b = n andalso
      let
        fun chkI i =
          if i >= n then true
          else
            let
              fun chkJ j =
                if j >= n then chkI (i + 1)
                else ComplexBall.overlaps (Vector.sub (Vector.sub (a, i), j),
                                           Vector.sub (Vector.sub (b, i), j))
                     andalso chkJ (j + 1)
            in
              chkJ 0
            end
      in
        chkI 0
      end
    end

  (* Compute approximate rank / kernel basis of complex ball matrix via Gaussian elimination *)
  fun ballMatKernelBasis (prec : int, m : ComplexBall.t vector vector)
        : ComplexBall.t vector list =
    let
      val n = Vector.length m
      val a = Array.tabulate (n, fn i => Array.tabulate (n, fn j => Vector.sub (Vector.sub (m, i), j)))
      val pivCols = Array.array (n, ~1)
      fun elim (row, col) =
        if row >= n orelse col >= n then row
        else
          let
            (* Find row >= row with entry not containing zero, maximizing |entry| *)
            fun findPiv (r, best) =
              if r >= n then best
              else
                let val e = Array.sub (Array.sub (a, r), col)
                in
                  if ComplexBall.containsZero e then findPiv (r + 1, best)
                  else
                    let val ab = ComplexBall.abs prec e
                    in
                      case best of
                        NONE => findPiv (r + 1, SOME (r, ab))
                      | SOME (_, bestAb) =>
                          if RealBall.gt (ab, bestAb) = RealBall.SurelyTrue then
                            findPiv (r + 1, SOME (r, ab))
                          else findPiv (r + 1, best)
                    end
                end
          in
            case findPiv (row, NONE) of
              NONE => elim (row, col + 1)
            | SOME (rPiv, _) =>
                let
                  val () =
                    if rPiv <> row then
                      let val tmp = Array.sub (a, row)
                      in Array.update (a, row, Array.sub (a, rPiv));
                         Array.update (a, rPiv, tmp) end
                    else ()
                  val pivVal = Array.sub (Array.sub (a, row), col)
                  fun scaleRow j =
                    if j >= n then ()
                    else
                      (Array.update (Array.sub (a, row), j,
                         ComplexBall.divide prec (Array.sub (Array.sub (a, row), j), pivVal));
                       scaleRow (j + 1))
                  val () = scaleRow col
                  fun clearOther r =
                    if r >= n then ()
                    else if r = row then clearOther (r + 1)
                    else
                      let val fac = Array.sub (Array.sub (a, r), col)
                      in
                        if ComplexBall.containsZero fac then clearOther (r + 1)
                        else
                          let
                            fun subJ j =
                              if j >= n then ()
                              else
                                (Array.update (Array.sub (a, r), j,
                                   ComplexBall.sub prec (Array.sub (Array.sub (a, r), j),
                                     ComplexBall.mul prec (fac, Array.sub (Array.sub (a, row), j))));
                                 subJ (j + 1))
                          in
                            subJ col;
                            clearOther (r + 1)
                          end
                      end
                  val () = clearOther 0
                  val () = Array.update (pivCols, row, col)
                in
                  elim (row + 1, col + 1)
                end
          end
      val rk = elim (0, 0)
      val pivList = List.tabulate (rk, fn i => Array.sub (pivCols, i))
      fun isPiv c = List.exists (fn x => x = c) pivList
      val freeCols = List.filter (fn c => not (isPiv c)) (List.tabulate (n, fn i => i))
      fun buildBasisVec (fc : int) : ComplexBall.t vector =
        let
          val v = Array.array (n, ComplexBall.zero)
          val () = Array.update (v, fc, ComplexBall.one)
          fun fillP r =
            if r >= rk then ()
            else
              let
                val pc = Array.sub (pivCols, r)
              in
                Array.update (v, pc, ComplexBall.neg (Array.sub (Array.sub (a, r), fc)));
                fillP (r + 1)
              end
          val () = fillP 0
        in
          Array.vector v
        end
    in
      List.map buildBasisVec freeCols
    end

  (* Determinant of complex ball matrix via Gaussian elimination *)
  fun ballMatDet (prec : int, m : ComplexBall.t vector vector) : ComplexBall.t =
    let
      val n = Vector.length m
    in
      if n = 0 then ComplexBall.one
      else
        let
          val a = Array.tabulate (n, fn i => Array.tabulate (n, fn j => Vector.sub (Vector.sub (m, i), j)))
          fun step (k : int, detAcc : ComplexBall.t) : ComplexBall.t =
            if k >= n then detAcc
            else
              let
                fun findPiv (r, best) =
                  if r >= n then best
                  else
                    let val e = Array.sub (Array.sub (a, r), k)
                    in
                      if ComplexBall.containsZero e then findPiv (r + 1, best)
                      else
                        let val ab = ComplexBall.abs prec e
                        in
                          case best of
                            NONE => findPiv (r + 1, SOME (r, ab))
                          | SOME (_, bAb) =>
                              if RealBall.gt (ab, bAb) = RealBall.SurelyTrue then
                                findPiv (r + 1, SOME (r, ab))
                              else findPiv (r + 1, best)
                        end
                    end
              in
                case findPiv (k, NONE) of
                  NONE => ComplexBall.zero
                | SOME (rPiv, _) =>
                    let
                      val det' =
                        if rPiv = k then detAcc
                        else
                          let val tmp = Array.sub (a, k)
                          in
                            Array.update (a, k, Array.sub (a, rPiv));
                            Array.update (a, rPiv, tmp);
                            ComplexBall.neg detAcc
                          end
                      val piv = Array.sub (Array.sub (a, k), k)
                      fun elimR r =
                        if r >= n then ()
                        else
                          let val fac = ComplexBall.divide prec (Array.sub (Array.sub (a, r), k), piv)
                          in
                            let
                              fun subC c =
                                if c >= n then ()
                                else
                                  (Array.update (Array.sub (a, r), c,
                                     ComplexBall.sub prec (Array.sub (Array.sub (a, r), c),
                                       ComplexBall.mul prec (fac, Array.sub (Array.sub (a, k), c))));
                                   subC (c + 1))
                            in
                              subC (k + 1);
                              elimR (r + 1)
                            end
                          end
                      val () = elimR (k + 1)
                    in
                      step (k + 1, ComplexBall.mul prec (det', piv))
                    end
              end
        in
          step (0, ComplexBall.one)
        end
    end

  (* Characteristic polynomial det(x*I - A) over ComplexBall via Faddeev-LeVerrier *)
  fun ballMatCharPoly (prec : int, m : ComplexBall.t vector vector) : ComplexBall.t vector =
    let
      val n = Vector.length m
    in
      if n = 0 then Vector.fromList [ComplexBall.one]
      else
        let
          fun tr mat =
            let
              fun go (i, acc) =
                if i >= n then acc
                else go (i + 1, ComplexBall.add prec (acc, Vector.sub (Vector.sub (mat, i), i)))
            in
              go (0, ComplexBall.zero)
            end
          fun addScaledId (mat, c) =
            Vector.tabulate (n, fn i =>
              Vector.tabulate (n, fn j =>
                if i = j then ComplexBall.add prec (Vector.sub (Vector.sub (mat, i), j), c)
                else Vector.sub (Vector.sub (mat, i), j)))
          val idM = Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => if i = j then ComplexBall.one else ComplexBall.zero))
          val cs = Array.array (n + 1, ComplexBall.zero)
          val () = Array.update (cs, n, ComplexBall.one)
          fun iter (k : int, bPrev : ComplexBall.t vector vector) : unit =
            if k > n then ()
            else
              let
                val ab = ballMatMul (prec, m, bPrev)
                val ck = ComplexBall.neg (ComplexBall.divide prec (tr ab, ComplexBall.fromInt k))
                val () = Array.update (cs, n - k, ck)
              in
                if k < n then iter (k + 1, addScaledId (ab, ck))
                else ()
              end
          val () = iter (1, idM)
        in
          Array.vector cs
        end
    end

  (* Compute det(I - T * A) from charPoly det(x * I - A) = sum c_i x^i: coeff of T^k is c_{n-k} *)
  fun ballEulerFromMat (prec : int, m : ComplexBall.t vector vector) : ComplexBall.t vector =
    let
      val n = Vector.length m
      val cp = ballMatCharPoly (prec, m)
    in
      Vector.tabulate (n + 1, fn k => Vector.sub (cp, n - k))
    end

  (* Restrict Phi to subspace spanned by basis vectors (rows/cols in basisList) *)
  fun restrictMatToSubspace (prec : int, phi : ComplexBall.t vector vector,
                             basis : ComplexBall.t vector list) : ComplexBall.t vector vector =
    let
      val k = List.length basis
      val n = Vector.length phi
    in
      if k = 0 then Vector.fromList []
      else
        let
          (* Solve B * X = Phi * B where columns of B are basis vectors *)
          val bVec = Vector.fromList basis
          fun applyPhi (v : ComplexBall.t vector) : ComplexBall.t vector =
            Vector.tabulate (n, fn i =>
              let
                fun go (j, acc) =
                  if j >= n then acc
                  else go (j + 1, ComplexBall.add prec (acc,
                    ComplexBall.mul prec (Vector.sub (Vector.sub (phi, i), j), Vector.sub (v, j))))
              in
                go (0, ComplexBall.zero)
              end)
          (* Select k independent rows of B (pivot rows) to solve small k x k system *)
          val bMat = Vector.tabulate (n, fn i => Vector.tabulate (k, fn j => Vector.sub (Vector.sub (bVec, j), i)))
          (* Find k linearly independent rows *)
          val a = Array.tabulate (k, fn j => Array.tabulate (n, fn i => Vector.sub (Vector.sub (bVec, j), i)))
          val chosen = Array.array (k, 0)
          fun pickRows (r, c) =
            if r >= k orelse c >= n then ()
            else
              let
                fun findP (i, best) =
                  if i >= k then best
                  else
                    let val e = Array.sub (Array.sub (a, i), c)
                    in
                      if ComplexBall.containsZero e then findP (i + 1, best)
                      else findP (i + 1, SOME i)
                    end
              in
                case findP (r, NONE) of
                  NONE => pickRows (r, c + 1)
                | SOME iPiv =>
                    let
                      val () =
                        if iPiv <> r then
                          let val tmp = Array.sub (a, r)
                          in Array.update (a, r, Array.sub (a, iPiv)); Array.update (a, iPiv, tmp) end
                        else ()
                      val piv = Array.sub (Array.sub (a, r), c)
                      fun elim i =
                        if i >= k then ()
                        else
                          let val fac = ComplexBall.divide prec (Array.sub (Array.sub (a, i), c), piv)
                          in
                            let
                              fun subJ j =
                                if j >= n then ()
                                else
                                  (Array.update (Array.sub (a, i), j,
                                     ComplexBall.sub prec (Array.sub (Array.sub (a, i), j),
                                       ComplexBall.mul prec (fac, Array.sub (Array.sub (a, r), j))));
                                   subJ (j + 1))
                            in
                              subJ c; elim (i + 1)
                            end
                          end
                      val () = elim (r + 1)
                      val () = Array.update (chosen, r, c)
                    in
                      pickRows (r + 1, c + 1)
                    end
              end
          val () = pickRows (0, 0)
          (* Solve k x k system B_sub * C = (Phi * B)_sub via Gaussian elimination *)
          val rhsCols = Vector.tabulate (k, fn j => applyPhi (Vector.sub (bVec, j)))
          val aug = Array.tabulate (k, fn r =>
            let val rowIdx = Array.sub (chosen, r)
            in
              Array.tabulate (2 * k, fn c =>
                if c < k then Vector.sub (Vector.sub (bMat, rowIdx), c)
                else Vector.sub (Vector.sub (rhsCols, c - k), rowIdx))
            end)
          fun gauss r =
            if r >= k then ()
            else
              let
                fun findP i =
                  if i >= k then r
                  else if not (ComplexBall.containsZero (Array.sub (Array.sub (aug, i), r))) then i
                  else findP (i + 1)
                val ip = findP r
                val () =
                  if ip <> r then
                    let val tmp = Array.sub (aug, r)
                    in Array.update (aug, r, Array.sub (aug, ip)); Array.update (aug, ip, tmp) end
                  else ()
                val piv = Array.sub (Array.sub (aug, r), r)
                fun scaleJ j =
                  if j >= 2 * k then ()
                  else (Array.update (Array.sub (aug, r), j,
                          ComplexBall.divide prec (Array.sub (Array.sub (aug, r), j), piv));
                        scaleJ (j + 1))
                val () = scaleJ r
                fun clearOther i =
                  if i >= k then ()
                  else if i = r then clearOther (i + 1)
                  else
                    let val fac = Array.sub (Array.sub (aug, i), r)
                    in
                      let
                        fun subJ j =
                          if j >= 2 * k then ()
                          else (Array.update (Array.sub (aug, i), j,
                                  ComplexBall.sub prec (Array.sub (Array.sub (aug, i), j),
                                    ComplexBall.mul prec (fac, Array.sub (Array.sub (aug, r), j))));
                                subJ (j + 1))
                      in
                        subJ r; clearOther (i + 1)
                      end
                    end
                val () = clearOther 0
              in
                gauss (r + 1)
              end
          val () = gauss 0
        in
          Vector.tabulate (k, fn i =>
            Vector.tabulate (k, fn j => Array.sub (Array.sub (aug, i), k + j)))
        end
    end

  fun ballPolyMul (prec : int, a : ComplexBall.t vector, b : ComplexBall.t vector)
        : ComplexBall.t vector =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val arr = Array.array (la + lb - 1, ComplexBall.zero)
          fun outer i =
            if i >= la then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= lb then ()
                  else
                    (Array.update (arr, i + j,
                       ComplexBall.add prec (Array.sub (arr, i + j),
                         ComplexBall.mul prec (ai, Vector.sub (b, j))));
                     inner (j + 1))
              in
                inner 0; outer (i + 1)
              end
          val () = outer 0
        in
          Array.vector arr
        end
    end

  (* ---- Constructors ---- *)

  fun trivial (p : IntInf.int) : rep =
    (checkPrime ("LocalGalRep.trivial", p);
     {p = p, blocks = [BChar {frobVal = SRat Rational.one, unitCond = 0, unitModOpt = NONE}]})

  fun unramifiedChar (p : IntInf.int, frobVal : ComplexBall.t) : rep =
    let
      val () = checkPrime ("LocalGalRep.unramifiedChar", p)
      val () =
        if ComplexBall.containsZero frobVal then
          MathError.raiseError (MathError.Domain, "LocalGalRep.unramifiedChar",
            "Frobenius eigenvalue must be nonzero")
        else ()
    in
      {p = p, blocks = [BChar {frobVal = SBall frobVal, unitCond = 0, unitModOpt = NONE}]}
    end

  fun unramifiedCharRat (p : IntInf.int, frobVal : Rational.t) : rep =
    let
      val () = checkPrime ("LocalGalRep.unramifiedCharRat", p)
      val () =
        if Rational.isZero frobVal then
          MathError.raiseError (MathError.Domain, "LocalGalRep.unramifiedCharRat",
            "Frobenius eigenvalue must be nonzero")
        else ()
    in
      {p = p, blocks = [BChar {frobVal = SRat frobVal, unitCond = 0, unitModOpt = NONE}]}
    end

  fun cyclotomicChar (p : IntInf.int, k : int) : rep =
    (checkPrime ("LocalGalRep.cyclotomicChar", p);
     {p = p, blocks = [BChar {frobVal = SRat (pPowerRat (p, ~k)), unitCond = 0, unitModOpt = NONE}]})

  fun tameChar (p : IntInf.int, frobVal : ComplexBall.t, orderM : int, expK : int) : rep =
    let
      val () = checkPrime ("LocalGalRep.tameChar", p)
      val () =
        if ComplexBall.containsZero frobVal then
          MathError.raiseError (MathError.Domain, "LocalGalRep.tameChar",
            "Frobenius eigenvalue must be nonzero")
        else if orderM < 1 orelse IntInf.rem (IntInf.- (p, oneI), IntInf.fromInt orderM) <> zeroI then
          MathError.raiseError (MathError.Domain, "LocalGalRep.tameChar",
            "orderM must be a positive divisor of p - 1")
        else ()
      val g = ZnStar.init p
      val pm1 = IntInf.- (p, oneI)
      val mInf = IntInf.fromInt orderM
      val qStep = IntInf.quot (pm1, mInf)
      val eVal = IntInf.mod (IntInf.* (IntInf.fromInt expK, qStep), pm1)
      val dch =
        if p = twoI then ZnStar.charFromVec (g, [])
        else ZnStar.charFromVec (g, [eVal])
      val cd = makeChar1D (p, SBall frobVal, SOME (g, dch))
    in
      {p = p, blocks = [BChar cd]}
    end

  fun localChar (p : IntInf.int, frobVal : ComplexBall.t, g : ZnStar.group, dch : ZnStar.dchar) : rep =
    let
      val () = checkPrime ("LocalGalRep.localChar", p)
      val () =
        if ComplexBall.containsZero frobVal then
          MathError.raiseError (MathError.Domain, "LocalGalRep.localChar",
            "Frobenius eigenvalue must be nonzero")
        else ()
    in
      {p = p, blocks = [BChar (makeChar1D (p, SBall frobVal, SOME (g, dch)))]}
    end

  fun fromDirichletCharAtPrime (p : IntInf.int, g : ZnStar.group, dch : ZnStar.dchar) : rep =
    let
      val () = checkPrime ("LocalGalRep.fromDirichletCharAtPrime", p)
      val (g0, chi0) = ZnStar.charToPrimitive (g, dch)
      val n0 = ZnStar.modulus g0
    in
      case MathBits.valuation (n0, p) of
        NONE =>
          (* Unramified at p: chi_p(p) = chi0(p) *)
          let
            val phase = ZnStar.charEvalRat (g0, chi0, p)
          in
            {p = p, blocks = [BChar {frobVal = SCyc phase, unitCond = 0, unitModOpt = NONE}]}
          end
      | SOME (0, _) =>
          let
            val phase = ZnStar.charEvalRat (g0, chi0, p)
          in
            {p = p, blocks = [BChar {frobVal = SCyc phase, unitCond = 0, unitModOpt = NONE}]}
          end
      | SOME (c, mRest) =>
          let
            val pc = powInf (p, c)
            val (chiPPart, chiMPart) = ZnStar.charDecompose (g0, chi0, pc)
            val (gP, chiPPrim) = ZnStar.charToPrimitive (g0, ZnStar.charConj (g0, chiPPart))
            val frobPhase =
              if mRest = oneI then Rational.zero
              else
                let
                  val (gM, chiMPrim) = ZnStar.charToPrimitive (g0, chiMPart)
                in
                  ZnStar.charEvalRat (gM, chiMPrim, p)
                end
            val cd = makeChar1D (p, SCyc frobPhase, SOME (gP, chiPPrim))
          in
            {p = p, blocks = [BChar cd]}
          end
    end

  fun blockDim (b : block) : int =
    case b of
      BChar _ => 1
    | BSpecial {n, ...} => n
    | BInducedQuad _ => 2
    | BGalois {dim, ...} => dim
    | BUnramMat {frobMat, ...} => matDim frobMat

  fun dimension (r : rep) : int =
    List.foldl (fn (b, acc) => acc + blockDim b) 0 (#blocks r)

  fun prime (r : rep) : IntInf.int = #p r

  fun principalSeries (r1 : rep, r2 : rep) : rep =
    if #p r1 <> #p r2 then
      MathError.raiseError (MathError.RingMismatch, "LocalGalRep.principalSeries",
        "representations must share the same prime p")
    else if dimension r1 <> 1 orelse dimension r2 <> 1 then
      MathError.raiseError (MathError.Domain, "LocalGalRep.principalSeries",
        "principalSeries requires two 1-dimensional characters")
    else
      {p = #p r1, blocks = #blocks r1 @ #blocks r2}

  fun steinberg (p : IntInf.int, n : int) : rep =
    let
      val () = checkPrime ("LocalGalRep.steinberg", p)
      val () =
        if n < 1 then
          MathError.raiseError (MathError.Domain, "LocalGalRep.steinberg",
            "Steinberg dimension n must be >= 1")
        else ()
      val triv = {frobVal = SRat Rational.one, unitCond = 0, unitModOpt = NONE}
    in
      if n = 1 then {p = p, blocks = [BChar triv]}
      else {p = p, blocks = [BSpecial {n = n, baseChar = triv}]}
    end

  fun special (n : int, baseRep : rep) : rep =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "LocalGalRep.special",
        "special dimension n must be >= 1")
    else if n = 1 then baseRep
    else
      let
        val p = #p baseRep
        fun liftBlock (b : block) : block list =
          case b of
            BChar c => [BSpecial {n = n, baseChar = c}]
          | BSpecial {n = m, baseChar = c} =>
              (* Clebsch-Gordan: Sp(n) (x) Sp(m) = (+) Sp(n + m - 1 - 2k) (x) |.|^k *)
              let
                val mn = Int.min (n, m)
              in
                List.tabulate (mn, fn k =>
                  let
                    val d = n + m - 1 - 2 * k
                    val cK = charTwistNorm (p, c, k)
                  in
                    if d = 1 then BChar cK else BSpecial {n = d, baseChar = cK}
                  end)
              end
          | _ =>
              MathError.raiseError (MathError.Unsupported, "LocalGalRep.special",
                "special twist supported on 1D characters and special representations")
      in
        {p = p, blocks = List.concat (List.map liftBlock (#blocks baseRep))}
      end

  fun inducedQuad {quadField, frobVal, condExp, unitPhase} : rep =
    let
      val () =
        if LocalField.degree quadField <> 2 then
          MathError.raiseError (MathError.Domain, "LocalGalRep.inducedQuad",
            "quadField must be a degree-2 extension of Q_p")
        else if condExp < 0 then
          MathError.raiseError (MathError.Domain, "LocalGalRep.inducedQuad",
            "condExp must be >= 0")
        else if ComplexBall.containsZero frobVal then
          MathError.raiseError (MathError.Domain, "LocalGalRep.inducedQuad",
            "frobVal must be nonzero")
        else ()
    in
      {
        p = LocalField.prime quadField,
        blocks = [BInducedQuad {
          quadField = quadField,
          frobVal = SBall frobVal,
          condExp = condExp,
          unitPhase = unitPhase
        }]
      }
    end

  fun inducedQuadUnram (quadField : LocalField.field, frobVal : ComplexBall.t) : rep =
    inducedQuad {
      quadField = quadField,
      frobVal = frobVal,
      condExp = 0,
      unitPhase = fn _ => Rational.zero
    }

  fun inducedQuadTame {quadField, frobVal, orderM, expK} : rep =
    let
      val () =
        if LocalField.degree quadField <> 2 then
          MathError.raiseError (MathError.Domain, "LocalGalRep.inducedQuadTame",
            "quadField must be a degree-2 extension of Q_p")
        else ()
      val p = LocalField.prime quadField
      val f = LocalField.inertiaDeg quadField
      val qE = powInf (p, f)
      val qm1 = IntInf.- (qE, oneI)
      val () =
        if orderM < 1 orelse IntInf.rem (qm1, IntInf.fromInt orderM) <> zeroI then
          MathError.raiseError (MathError.Domain, "LocalGalRep.inducedQuadTame",
            "orderM must divide q_E - 1")
        else ()
      val kMod = expK mod orderM
    in
      if kMod = 0 then
        inducedQuadUnram (quadField, frobVal)
      else
        let
          val tw = LocalField.tower quadField
          val ff = LocalField.residueField quadField
          val {gen = primGen, groupOrderFactors = facQm1} = FiniteField.primRoot ff
          fun uPhase (u : PadicExt.elt) : Rational.t =
            let
              val uBar = PadicExt.reduceToResidue (tw, u)
              val logE = Option.valOf (FiniteField.dlog (ff, uBar, primGen, SOME facQm1))
              val num = IntInf.mod (IntInf.* (IntInf.fromInt kMod, logE), IntInf.fromInt orderM)
            in
              Rational.make (num, IntInf.fromInt orderM)
            end
        in
          inducedQuad {
            quadField = quadField,
            frobVal = frobVal,
            condExp = 1,
            unitPhase = uPhase
          }
        end
    end

  fun fromLocalFieldRegular (lf : LocalField.field) : rep =
    let
      val ag = LocalField.automorphismGroup lf
      val () =
        if not (#isGalois ag) then
          MathError.raiseError (MathError.Domain, "LocalGalRep.fromLocalFieldRegular",
            "local field must be Galois over Q_p")
        else ()
      val m = #order ag
      val f = LocalField.inertiaDeg lf
      val traces = Vector.tabulate (m, fn i =>
        if i = 0 then Rational.fromInt m else Rational.zero)
      (* On V^I = C[G / G_0] (dim f), Frobenius permutes cyclically -> eigenvalues e^{2*pi*i*j/f} *)
      val frobVals = List.tabulate (f, fn j =>
        evalScalar internalPrec (SCyc (Rational.make (IntInf.fromInt j, IntInf.fromInt f))))
    in
      {
        p = LocalField.prime lf,
        blocks = [BGalois {
          localField = lf,
          dim = m,
          traceVals = traces,
          frobValsOpt = SOME frobVals
        }]
      }
    end

  fun fromLocalFieldChar {localField, dim, traceVals, frobValsOpt} : rep =
    let
      val ag = LocalField.automorphismGroup localField
      val () =
        if not (#isGalois ag) then
          MathError.raiseError (MathError.Domain, "LocalGalRep.fromLocalFieldChar",
            "localField must be Galois over Q_p")
        else if dim < 1 then
          MathError.raiseError (MathError.Domain, "LocalGalRep.fromLocalFieldChar",
            "dimension must be >= 1")
        else if Vector.length traceVals <> #order ag then
          MathError.raiseError (MathError.DimensionMismatch, "LocalGalRep.fromLocalFieldChar",
            "traceVals length must equal |Aut(localField)|")
        else ()
    in
      {
        p = LocalField.prime localField,
        blocks = [BGalois {
          localField = localField,
          dim = dim,
          traceVals = traceVals,
          frobValsOpt = frobValsOpt
        }]
      }
    end

  fun fromUnramMatrices (p : IntInf.int, frobMat : ComplexBall.t vector vector,
                         monoMat : ComplexBall.t vector vector) : rep =
    let
      val () = checkPrime ("LocalGalRep.fromUnramMatrices", p)
      val n = checkSquareMat ("LocalGalRep.fromUnramMatrices", frobMat)
      val n2 = checkSquareMat ("LocalGalRep.fromUnramMatrices", monoMat)
      val () =
        if n <> n2 then
          MathError.raiseError (MathError.DimensionMismatch, "LocalGalRep.fromUnramMatrices",
            "frobMat and monoMat must have the same dimension")
        else ()
      val detF = ballMatDet (internalPrec, frobMat)
      val () =
        if ComplexBall.containsZero detF then
          MathError.raiseError (MathError.Domain, "LocalGalRep.fromUnramMatrices",
            "geometric Frobenius matrix must be invertible")
        else ()
      (* Check Weil-Deligne relation Phi * N = p^{-1} * N * Phi *)
      val lhs = ballMatMul (internalPrec, frobMat, monoMat)
      val rhsRaw = ballMatMul (internalPrec, monoMat, frobMat)
      val invP = ComplexBall.fromRational internalPrec (Rational.make (oneI, p))
      val rhs = Vector.map (fn row => Vector.map (fn c => ComplexBall.mul internalPrec (invP, c)) row) rhsRaw
      val () =
        if not (ballMatEqOverlap (lhs, rhs)) then
          MathError.raiseError (MathError.Domain, "LocalGalRep.fromUnramMatrices",
            "matrices violate Weil-Deligne relation Phi * N = p^-1 * N * Phi")
        else ()
    in
      {p = p, blocks = [BUnramMat {frobMat = frobMat, monoMat = monoMat}]}
    end

  (* ---- Representation operations ---- *)

  fun directSum (r1 : rep, r2 : rep) : rep =
    if #p r1 <> #p r2 then
      MathError.raiseError (MathError.RingMismatch, "LocalGalRep.directSum",
        "representations must share the same prime p")
    else
      {p = #p r1, blocks = #blocks r1 @ #blocks r2}

  fun twistInducedByChar (p : IntInf.int, iq : induced_quad_data, c : char1d_data) : induced_quad_data =
    let
      val quadF = #quadField iq
      val tw = LocalField.tower quadF
      val f = LocalField.inertiaDeg quadF
      val e = LocalField.ramIndex quadF
      val qp = Padic.makeField p
      (* Evaluate c(N_{E/Q_p}(pi_E)) *)
      val nPi = PadicExt.norm (tw, PadicExt.uniformizer tw)
      val nPiRat = Padic.lift (qp, nPi)
      val nPiUnit = Rational./ (nPiRat, Rational.fromIntInf (powInf (p, f)))
      val cAtNPiUnit =
        case #unitModOpt c of
          NONE => SRat Rational.one
        | SOME (g, chi) =>
            let
              val m = ZnStar.modulus g
              val {u = denInv, ...} = FactorInt.gcdExt (IntInf.mod (Rational.den nPiUnit, m), m)
              val res = IntInf.mod (IntInf.* (Rational.num nPiUnit, denInv), m)
            in
              SCyc (ZnStar.charEvalRat (g, chi, res))
            end
      val newFrob = scalarMul (#frobVal iq, scalarMul (scalarPowInt (#frobVal c, f), cAtNPiUnit))
      val newCond = Int.max (#condExp iq, e * #unitCond c)
      fun newPhase (u : PadicExt.elt) : Rational.t =
        let
          val baseP = (#unitPhase iq) u
          val cP =
            case #unitModOpt c of
              NONE => Rational.zero
            | SOME (g, chi) =>
                let
                  val m = ZnStar.modulus g
                  val nu = PadicExt.norm (tw, u)
                  val nuR = Padic.lift (qp, nu)
                  val {u = dInv, ...} = FactorInt.gcdExt (IntInf.mod (Rational.den nuR, m), m)
                  val res = IntInf.mod (IntInf.* (Rational.num nuR, dInv), m)
                in
                  ZnStar.charEvalRat (g, chi, res)
                end
        in
          fracPartRat (Rational.+ (baseP, cP))
        end
    in
      {quadField = quadF, frobVal = newFrob, condExp = newCond, unitPhase = newPhase}
    end

  fun tensorBlocks (p : IntInf.int, b1 : block, b2 : block) : block list =
    case (b1, b2) of
      (BChar c1, BChar c2) => [BChar (charMul (p, c1, c2))]
    | (BChar c, BSpecial {n, baseChar}) =>
        [BSpecial {n = n, baseChar = charMul (p, c, baseChar)}]
    | (BSpecial {n, baseChar}, BChar c) =>
        [BSpecial {n = n, baseChar = charMul (p, baseChar, c)}]
    | (BSpecial {n = m, baseChar = c1}, BSpecial {n = n, baseChar = c2}) =>
        let
          val mn = Int.min (m, n)
          val cProd = charMul (p, c1, c2)
        in
          List.tabulate (mn, fn k =>
            let
              val d = m + n - 1 - 2 * k
              val cK = charTwistNorm (p, cProd, k)
            in
              if d = 1 then BChar cK else BSpecial {n = d, baseChar = cK}
            end)
        end
    | (BChar c, BInducedQuad iq) => [BInducedQuad (twistInducedByChar (p, iq, c))]
    | (BInducedQuad iq, BChar c) => [BInducedQuad (twistInducedByChar (p, iq, c))]
    | (BChar c, BUnramMat {frobMat, monoMat}) =>
        if #unitCond c = 0 then
          let
            val s = evalScalar internalPrec (#frobVal c)
            val scaledF = Vector.map (fn row => Vector.map (fn x => ComplexBall.mul internalPrec (s, x)) row) frobMat
          in
            [BUnramMat {frobMat = scaledF, monoMat = monoMat}]
          end
        else
          MathError.raiseError (MathError.Unsupported, "LocalGalRep.tensor",
            "ramified twist of general matrix block not supported")
    | (BUnramMat _, BChar _) => tensorBlocks (p, b2, b1)
    | (BGalois g1, BGalois g2) =>
        if LocalField.definingPoly (#localField g1) = LocalField.definingPoly (#localField g2) andalso
           Vector.length (#traceVals g1) = Vector.length (#traceVals g2) then
          let
            val traces = Vector.tabulate (Vector.length (#traceVals g1), fn i =>
              Rational.* (Vector.sub (#traceVals g1, i), Vector.sub (#traceVals g2, i)))
          in
            [BGalois {
              localField = #localField g1,
              dim = #dim g1 * #dim g2,
              traceVals = traces,
              frobValsOpt = NONE
            }]
          end
        else
          MathError.raiseError (MathError.Unsupported, "LocalGalRep.tensor",
            "tensor of Galois blocks over distinct local fields not supported")
    | _ =>
        MathError.raiseError (MathError.Unsupported, "LocalGalRep.tensor",
          "unsupported tensor combination of Weil-Deligne blocks")

  fun tensor (r1 : rep, r2 : rep) : rep =
    if #p r1 <> #p r2 then
      MathError.raiseError (MathError.RingMismatch, "LocalGalRep.tensor",
        "representations must share the same prime p")
    else
      let
        val p = #p r1
        val blocks = List.concat (List.map (fn b1 =>
          List.concat (List.map (fn b2 => tensorBlocks (p, b1, b2)) (#blocks r2))) (#blocks r1))
      in
        {p = p, blocks = blocks}
      end

  fun dualBlock (p : IntInf.int, b : block) : block =
    case b of
      BChar c => BChar (charInv (p, c))
    | BSpecial {n, baseChar} =>
        (* (Sp(n) (x) chi)^v = Sp(n) (x) chi^{-1} (x) |.|^{-(n-1)} *)
        BSpecial {n = n, baseChar = charTwistNorm (p, charInv (p, baseChar), ~(n - 1))}
    | BInducedQuad {quadField, frobVal, condExp, unitPhase} =>
        BInducedQuad {
          quadField = quadField,
          frobVal = scalarInv frobVal,
          condExp = condExp,
          unitPhase = fn u => fracPartRat (Rational.~ (unitPhase u))
        }
    | BGalois {localField, dim, traceVals, frobValsOpt} =>
        let
          val ag = LocalField.automorphismGroup localField
          val m = #order ag
          val mulT = #mulTable ag
          fun invIdx i =
            let
              fun scan j =
                if j >= m then 0
                else if Vector.sub (Vector.sub (mulT, i), j) = 0 then j
                else scan (j + 1)
            in
              scan 0
            end
          val dualTraces = Vector.tabulate (m, fn i => Vector.sub (traceVals, invIdx i))
          val dualFrob = Option.map (List.map (ComplexBall.inv internalPrec)) frobValsOpt
        in
          BGalois {
            localField = localField,
            dim = dim,
            traceVals = dualTraces,
            frobValsOpt = dualFrob
          }
        end
    | BUnramMat {frobMat, monoMat} =>
        (* Transpose-inverse of frobMat, negative transpose of monoMat *)
        let
          val n = Vector.length frobMat
          fun transpose m =
            Vector.tabulate (n, fn i => Vector.tabulate (n, fn j => Vector.sub (Vector.sub (m, j), i)))
          val negMonoT = Vector.map (fn row => Vector.map ComplexBall.neg row) (transpose monoMat)
          (* Invert frobMat^T via Gauss-Jordan *)
          val ft = transpose frobMat
          val aug = Array.tabulate (n, fn i =>
            Array.tabulate (2 * n, fn j =>
              if j < n then Vector.sub (Vector.sub (ft, i), j)
              else if j - n = i then ComplexBall.one else ComplexBall.zero))
          fun gj r =
            if r >= n then ()
            else
              let
                fun findP i =
                  if i >= n then r
                  else if not (ComplexBall.containsZero (Array.sub (Array.sub (aug, i), r))) then i
                  else findP (i + 1)
                val ip = findP r
                val () =
                  if ip <> r then
                    let val tmp = Array.sub (aug, r)
                    in Array.update (aug, r, Array.sub (aug, ip)); Array.update (aug, ip, tmp) end
                  else ()
                val piv = Array.sub (Array.sub (aug, r), r)
                fun sc j =
                  if j >= 2 * n then ()
                  else (Array.update (Array.sub (aug, r), j,
                          ComplexBall.divide internalPrec (Array.sub (Array.sub (aug, r), j), piv));
                        sc (j + 1))
                val () = sc r
                fun clr i =
                  if i >= n then ()
                  else if i = r then clr (i + 1)
                  else
                    let val fac = Array.sub (Array.sub (aug, i), r)
                    in
                      let
                        fun subJ j =
                          if j >= 2 * n then ()
                          else (Array.update (Array.sub (aug, i), j,
                                  ComplexBall.sub internalPrec (Array.sub (Array.sub (aug, i), j),
                                    ComplexBall.mul internalPrec (fac, Array.sub (Array.sub (aug, r), j))));
                                subJ (j + 1))
                      in
                        subJ r; clr (i + 1)
                      end
                    end
                val () = clr 0
              in
                gj (r + 1)
              end
          val () = gj 0
          val invFT = Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => Array.sub (Array.sub (aug, i), n + j)))
        in
          BUnramMat {frobMat = invFT, monoMat = negMonoT}
        end

  fun dual (r : rep) : rep =
    {p = #p r, blocks = List.map (fn b => dualBlock (#p r, b)) (#blocks r)}

  fun twist (r : rep, chi : rep) : rep =
    if #p r <> #p chi then
      MathError.raiseError (MathError.RingMismatch, "LocalGalRep.twist",
        "representations must share the same prime p")
    else if dimension chi <> 1 then
      MathError.raiseError (MathError.Domain, "LocalGalRep.twist",
        "twist character must be 1-dimensional")
    else
      tensor (r, chi)

  fun twistUnram (r : rep, alpha : ComplexBall.t) : rep =
    twist (r, unramifiedChar (#p r, alpha))

  fun cyclotomicTwist (r : rep, k : int) : rep =
    twist (r, cyclotomicChar (#p r, k))

  fun detOfBlock (p : IntInf.int, b : block) : char1d_data =
    case b of
      BChar c => c
    | BSpecial {n, baseChar} =>
        (* det(Sp(n) (x) chi) = chi^n (x) |.|^(n(n-1)/2) *)
        charTwistNorm (p, charPow (p, baseChar, n), n * (n - 1) div 2)
    | BInducedQuad iq =>
        (* det(Ind_{E/Q_p}(chi)) = eta_E * (chi |_{Q_p^*}) *)
        let
          val etaE = quadCharacterOfField (#quadField iq)
          val rest = restrictQuadCharToQp iq
        in
          charMul (p, etaE, rest)
        end
    | BUnramMat {frobMat, ...} =>
        {frobVal = SBall (ballMatDet (internalPrec, frobMat)), unitCond = 0, unitModOpt = NONE}
    | BGalois {localField, dim, traceVals, ...} =>
        if LocalField.degree localField = 2 andalso dim = 2 andalso
           Rational.compare (Vector.sub (traceVals, 0), Rational.fromInt 2) = EQUAL andalso
           Rational.isZero (Vector.sub (traceVals, 1)) then
          quadCharacterOfField localField
        else
          {frobVal = SRat Rational.one, unitCond = 0, unitModOpt = NONE}

  fun determinant (r : rep) : rep =
    let
      val p = #p r
      val triv = {frobVal = SRat Rational.one, unitCond = 0, unitModOpt = NONE}
      val detChar = List.foldl (fn (b, acc) => charMul (p, acc, detOfBlock (p, b))) triv (#blocks r)
    in
      {p = p, blocks = [BChar detChar]}
    end

  (* Check if an unramified Frobenius matrix is diagonalizable (semisimple) *)
  fun isMatSemisimple (frobMat : ComplexBall.t vector vector) : bool =
    let
      val n = Vector.length frobMat
    in
      if n <= 1 then true
      else
        let
          (* Check off-diagonal upper-triangular Jordan defect on small matrices / charPoly squarefreeness *)
          val cp = ballMatCharPoly (internalPrec, frobMat)
          (* Compute derivative cp' and test gcd/roots via PolyFactor.rootsComplexBall *)
          val rts = PolyFactor.rootsComplexBall internalPrec cp
          (* Group distinct eigenvalues and check sum of geometric multiplicities = n *)
          fun groupRoots ([], acc) = acc
            | groupRoots (z :: zs, acc) =
                if List.exists (fn w => ComplexBall.overlaps (z, w)) acc then groupRoots (zs, acc)
                else groupRoots (zs, z :: acc)
          val distinct = groupRoots (rts, [])
          fun geomMult (lam : ComplexBall.t) : int =
            let
              val shifted = Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j =>
                  if i = j then ComplexBall.sub internalPrec (Vector.sub (Vector.sub (frobMat, i), j), lam)
                  else Vector.sub (Vector.sub (frobMat, i), j)))
            in
              List.length (ballMatKernelBasis (internalPrec, shifted))
            end
          val totalGeom = List.foldl (fn (lam, acc) => acc + geomMult lam) 0 distinct
        in
          totalGeom >= n
        end
    end

  fun isSemisimple (r : rep) : bool =
    List.all (fn b =>
      case b of
        BUnramMat {frobMat, ...} => isMatSemisimple frobMat
      | _ => true) (#blocks r)

  fun frobeniusSemisimplify (r : rep) : rep =
    let
      val p = #p r
      fun ssBlock (b : block) : block list =
        case b of
          BUnramMat {frobMat, monoMat} =>
            let
              val n = Vector.length frobMat
              val monoIsZero =
                Vector.all (fn row => Vector.all ComplexBall.containsZero row) monoMat
            in
              if monoIsZero then
                (* Diagonalize Frobenius by taking roots of charPoly *)
                let
                  val cp = ballMatCharPoly (internalPrec, frobMat)
                  val rts = PolyFactor.rootsComplexBall internalPrec cp
                in
                  List.map (fn lam =>
                    BChar {frobVal = SBall lam, unitCond = 0, unitModOpt = NONE}) rts
                end
              else if isMatSemisimple frobMat then
                [b]
              else
                (* Replace Phi with diagonal matrix of its eigenvalues when N is zero on Jordan off-diags *)
                let
                  val cp = ballMatCharPoly (internalPrec, frobMat)
                  val rts = Vector.fromList (PolyFactor.rootsComplexBall internalPrec cp)
                  val diagF = Vector.tabulate (n, fn i =>
                    Vector.tabulate (n, fn j =>
                      if i = j andalso i < Vector.length rts then Vector.sub (rts, i)
                      else ComplexBall.zero))
                in
                  [BUnramMat {frobMat = diagF, monoMat = monoMat}]
                end
            end
        | _ => [b]
    in
      {p = p, blocks = List.concat (List.map ssBlock (#blocks r))}
    end

  (* ---- Exact invariants: Artin & Swan conductors, inertia, Euler factor, epsilon/root number ---- *)

  fun galoisInvariants (gr : galois_rep_data)
        : {inertiaDim : int, artin : int, swan : int} =
    let
      val lf = #localField gr
      val ag = LocalField.automorphismGroup lf
      val rf = LocalField.ramificationFiltration lf
      val elems = #elements ag
      val g0List = #inertiaIndices rf
      val g0Ord = List.length g0List
      val trs = #traceVals gr
      val dimR = Rational.fromInt (#dim gr)

      (* dim V^{G_0} = (1/|G_0|) * sum_{sigma in G_0} tr(sigma) *)
      val sumG0 = List.foldl (fn (idx, acc) => Rational.+ (acc, Vector.sub (trs, idx)))
                    Rational.zero g0List
      val iDim = IntInf.toInt (IntInf.quot (Rational.num (Rational./ (sumG0, Rational.fromInt g0Ord)),
                                            Rational.den (Rational./ (sumG0, Rational.fromInt g0Ord))))

      (* Serre's formula:
         a(rho) = (1/|G_0|) * sum_{sigma in G_0 \ {1}} i_G(sigma) * (dim - tr(sigma))
         sw(rho) = (1/|G_0|) * sum_{sigma in G_1 \ {1}} (i_G(sigma) - 1) * (dim - tr(sigma)) *)
      fun accum (idx : int, (artAcc, swAcc)) =
        if idx = 0 then (artAcc, swAcc)
        else
          case LocalField.ramificationIndexOf (lf, Vector.sub (elems, idx)) of
            NONE => (artAcc, swAcc)
          | SOME ig =>
              if ig <= 0 then (artAcc, swAcc)
              else
                let
                  val diff = Rational.- (dimR, Vector.sub (trs, idx))
                  val artTerm = Rational.* (Rational.fromInt ig, diff)
                  val swTerm = Rational.* (Rational.fromInt (ig - 1), diff)
                in
                  (Rational.+ (artAcc, artTerm), Rational.+ (swAcc, swTerm))
                end
      val (artSum, swSum) = List.foldl accum (Rational.zero, Rational.zero) g0List
      val artQ = Rational./ (artSum, Rational.fromInt g0Ord)
      val swQ = Rational./ (swSum, Rational.fromInt g0Ord)
    in
      {
        inertiaDim = iDim,
        artin = IntInf.toInt (IntInf.quot (Rational.num artQ, Rational.den artQ)),
        swan = IntInf.toInt (IntInf.quot (Rational.num swQ, Rational.den swQ))
      }
    end

  fun blockInertiaDim (b : block) : int =
    case b of
      BChar c => if #unitCond c = 0 then 1 else 0
    | BSpecial {n, baseChar} => if #unitCond baseChar = 0 then n else 0
    | BInducedQuad iq =>
        if #condExp iq = 0 then LocalField.inertiaDeg (#quadField iq) else 0
    | BGalois gr => #inertiaDim (galoisInvariants gr)
    | BUnramMat {frobMat, ...} => matDim frobMat

  fun blockMonodromyKerDim (b : block) : int =
    case b of
      BChar c => if #unitCond c = 0 then 1 else 0
    | BSpecial {baseChar, ...} => if #unitCond baseChar = 0 then 1 else 0
    | BInducedQuad iq =>
        if #condExp iq = 0 then LocalField.inertiaDeg (#quadField iq) else 0
    | BGalois gr => #inertiaDim (galoisInvariants gr)
    | BUnramMat {monoMat, ...} => List.length (ballMatKernelBasis (internalPrec, monoMat))

  fun blockArtin (b : block) : int =
    case b of
      BChar c => #unitCond c
    | BSpecial {n, baseChar} =>
        if #unitCond baseChar = 0 then n - 1
        else n * #unitCond baseChar
    | BInducedQuad iq =>
        LocalField.discVal (#quadField iq) + LocalField.inertiaDeg (#quadField iq) * #condExp iq
    | BGalois gr => #artin (galoisInvariants gr)
    | BUnramMat {frobMat, monoMat} =>
        matDim frobMat - List.length (ballMatKernelBasis (internalPrec, monoMat))

  fun blockSwan (b : block) : int =
    case b of
      BChar c => Int.max (0, #unitCond c - 1)
    | BSpecial {n, baseChar} => n * Int.max (0, #unitCond baseChar - 1)
    | BInducedQuad iq =>
        let
          val a = blockArtin b
          val iDim = blockInertiaDim b
        in
          a - (2 - iDim)
        end
    | BGalois gr => #swan (galoisInvariants gr)
    | BUnramMat _ => 0

  fun inertiaDim (r : rep) : int =
    List.foldl (fn (b, acc) => acc + blockInertiaDim b) 0 (#blocks r)

  fun inertiaMonodromyDim (r : rep) : int =
    List.foldl (fn (b, acc) => acc + blockMonodromyKerDim b) 0 (#blocks r)

  fun artinConductor (r : rep) : int =
    List.foldl (fn (b, acc) => acc + blockArtin b) 0 (#blocks r)

  fun swanConductor (r : rep) : int =
    List.foldl (fn (b, acc) => acc + blockSwan b) 0 (#blocks r)

  fun isUnramified (r : rep) : bool = artinConductor r = 0
  fun isTamelyRamified (r : rep) : bool = swanConductor r = 0

  fun blockFrobEigenvalues (prec : int, p : IntInf.int, b : block) : ComplexBall.t list =
    case b of
      BChar c =>
        if #unitCond c = 0 then [evalScalar prec (#frobVal c)] else []
    | BSpecial {n, baseChar} =>
        if #unitCond baseChar = 0 then
          [evalScalar prec (scalarMul (#frobVal baseChar, SRat (pPowerRat (p, ~(n - 1)))))]
        else []
    | BInducedQuad iq =>
        if #condExp iq > 0 then []
        else
          let
            val f = LocalField.inertiaDeg (#quadField iq)
            val beta = evalScalar prec (#frobVal iq)
          in
            if f = 1 then [beta]
            else
              (* Roots of 1 - beta * T^2 = 0 -> eigenvalues +sqrt(beta), -sqrt(beta) *)
              let val sq = ComplexBall.sqrt prec beta
              in [sq, ComplexBall.neg sq] end
          end
    | BGalois gr =>
        (case #frobValsOpt gr of
           SOME vs => vs
         | NONE =>
             let val iDim = #inertiaDim (galoisInvariants gr)
             in List.tabulate (iDim, fn _ => ComplexBall.one) end)
    | BUnramMat {frobMat, monoMat} =>
        let
          val kerB = ballMatKernelBasis (prec, monoMat)
          val rest = restrictMatToSubspace (prec, frobMat, kerB)
        in
          if Vector.length rest = 0 then []
          else PolyFactor.rootsComplexBall prec (ballMatCharPoly (prec, rest))
        end

  fun inertiaInvariants (prec : int) (r : rep) : inertia_invariants =
    let
      val p = #p r
      val eigs = List.concat (List.map (fn b => blockFrobEigenvalues (prec, p, b)) (#blocks r))
    in
      {
        inertiaDim = inertiaDim r,
        monodromyKerDim = inertiaMonodromyDim r,
        frobEigenvalues = eigs
      }
    end

  fun blockEulerPoly (prec : int, p : IntInf.int, b : block) : ComplexBall.t PolyCtx.poly =
    case b of
      BChar c =>
        if #unitCond c = 0 then
          Vector.fromList [ComplexBall.one, ComplexBall.neg (evalScalar prec (#frobVal c))]
        else Vector.fromList [ComplexBall.one]
    | BSpecial {n, baseChar} =>
        if #unitCond baseChar = 0 then
          let
            val lam = evalScalar prec (scalarMul (#frobVal baseChar, SRat (pPowerRat (p, ~(n - 1)))))
          in
            Vector.fromList [ComplexBall.one, ComplexBall.neg lam]
          end
        else Vector.fromList [ComplexBall.one]
    | BInducedQuad iq =>
        if #condExp iq > 0 then Vector.fromList [ComplexBall.one]
        else
          let
            val f = LocalField.inertiaDeg (#quadField iq)
            val beta = evalScalar prec (#frobVal iq)
          in
            if f = 1 then
              Vector.fromList [ComplexBall.one, ComplexBall.neg beta]
            else
              (* 1 - beta * T^2 *)
              Vector.fromList [ComplexBall.one, ComplexBall.zero, ComplexBall.neg beta]
          end
    | BGalois gr =>
        let
          val eigs = blockFrobEigenvalues (prec, p, b)
        in
          List.foldl (fn (lam, acc) =>
            ballPolyMul (prec, acc, Vector.fromList [ComplexBall.one, ComplexBall.neg lam]))
            (Vector.fromList [ComplexBall.one]) eigs
        end
    | BUnramMat {frobMat, monoMat} =>
        let
          val kerB = ballMatKernelBasis (prec, monoMat)
          val rest = restrictMatToSubspace (prec, frobMat, kerB)
        in
          ballEulerFromMat (prec, rest)
        end

  fun eulerFactor (prec : int) (r : rep) : ComplexBall.t PolyCtx.poly =
    let
      val p = #p r
    in
      List.foldl (fn (b, acc) => ballPolyMul (prec, acc, blockEulerPoly (prec, p, b)))
        (Vector.fromList [ComplexBall.one]) (#blocks r)
    end

  fun blockEulerRatOpt (p : IntInf.int, b : block) : RatPoly.t option =
    case b of
      BChar c =>
        if #unitCond c > 0 then SOME RatPoly.one
        else
          Option.map (fn q => RatPoly.fromCoeffs (Vector.fromList [Rational.one, Rational.~ q]))
            (scalarToRatOpt (#frobVal c))
    | BSpecial {n, baseChar} =>
        if #unitCond baseChar > 0 then SOME RatPoly.one
        else
          Option.map (fn q => RatPoly.fromCoeffs (Vector.fromList [Rational.one, Rational.~ q]))
            (scalarToRatOpt (scalarMul (#frobVal baseChar, SRat (pPowerRat (p, ~(n - 1))))))
    | BInducedQuad iq =>
        if #condExp iq > 0 then SOME RatPoly.one
        else
          (case scalarToRatOpt (#frobVal iq) of
             NONE => NONE
           | SOME q =>
               if LocalField.inertiaDeg (#quadField iq) = 1 then
                 SOME (RatPoly.fromCoeffs (Vector.fromList [Rational.one, Rational.~ q]))
               else
                 SOME (RatPoly.fromCoeffs (Vector.fromList [Rational.one, Rational.zero, Rational.~ q])))
    | BGalois gr =>
        let
          val lf = #localField gr
          val f = LocalField.inertiaDeg lf
          val m = LocalField.degree lf
        in
          if #dim gr = m andalso
             Rational.compare (Vector.sub (#traceVals gr, 0), Rational.fromInt m) = EQUAL andalso
             Vector.all (fn idx => idx = 0 orelse Rational.isZero (Vector.sub (#traceVals gr, idx)))
               (Vector.tabulate (m, fn i => i)) then
            (* Regular rep: Euler factor is 1 - T^f *)
            SOME (RatPoly.fromCoeffs (Vector.tabulate (f + 1, fn i =>
              if i = 0 then Rational.one
              else if i = f then Rational.fromInt (~1)
              else Rational.zero)))
          else NONE
        end
    | BUnramMat _ => NONE

  fun eulerFactorRatOpt (r : rep) : RatPoly.t option =
    let
      val p = #p r
      fun go ([], acc) = SOME acc
        | go (b :: bs, acc) =
            case blockEulerRatOpt (p, b) of
              NONE => NONE
            | SOME pb => go (bs, RatPoly.mul (acc, pb))
    in
      go (#blocks r, RatPoly.one)
    end

  fun blockEpsilon (prec : int, p : IntInf.int, b : block) : ComplexBall.t =
    case b of
      BChar c => charEpsilon (prec, p, c)
    | BSpecial {n, baseChar} =>
        if #unitCond baseChar = 0 then
          (* Unramified Sp(n) (x) chi: det(-Phi | V / ker(N)) = prod_{j=0}^{n-2} (-alpha * p^{-j}) *)
          let
            val alpha = evalScalar prec (#frobVal baseChar)
            fun prodJ (j, acc) =
              if j >= n - 1 then acc
              else
                let
                  val pNegJ = ComplexBall.fromRational prec (pPowerRat (p, ~j))
                  val term = ComplexBall.neg (ComplexBall.mul prec (alpha, pNegJ))
                in
                  prodJ (j + 1, ComplexBall.mul prec (acc, term))
                end
          in
            prodJ (0, ComplexBall.one)
          end
        else
          (* Ramified Sp(n) (x) chi: V^I = 0 -> prod_{j=0}^{n-1} eps(chi * |.|^j) *)
          let
            fun prodJ (j, acc) =
              if j >= n then acc
              else
                let
                  val cj = charTwistNorm (p, baseChar, j)
                in
                  prodJ (j + 1, ComplexBall.mul prec (acc, charEpsilon (prec, p, cj)))
                end
          in
            prodJ (0, ComplexBall.one)
          end
    | BInducedQuad iq => inducedQuadEpsilon (prec, iq)
    | BUnramMat {frobMat, monoMat} =>
        (* Unramified (Phi, N): eps = det(-Phi | V / ker(N)) = det(-Phi | V) / det(-Phi | ker(N)) *)
        let
          val n = Vector.length frobMat
          val negPhi = Vector.map (fn row => Vector.map ComplexBall.neg row) frobMat
          val detAll = ballMatDet (prec, negPhi)
          val kerB = ballMatKernelBasis (prec, monoMat)
          val rest = restrictMatToSubspace (prec, negPhi, kerB)
          val detKer = ballMatDet (prec, rest)
          val _ = n
        in
          ComplexBall.divide prec (detAll, detKer)
        end
    | BGalois gr =>
        let
          val lf = #localField gr
        in
          if LocalField.degree lf = 2 andalso #dim gr = 2 andalso
             Rational.compare (Vector.sub (#traceVals gr, 0), Rational.fromInt 2) = EQUAL andalso
             Rational.isZero (Vector.sub (#traceVals gr, 1)) then
            (* Regular rep of quadratic extension = 1 (+) eta_E *)
            charEpsilon (prec, p, quadCharacterOfField lf)
          else if #artin (galoisInvariants gr) = 0 then
            ComplexBall.one
          else
            MathError.raiseError (MathError.Unsupported, "LocalGalRep.epsilonFactor",
              "epsilon factor for general non-quadratic Galois block requires character induction")
        end

  fun epsilonFactor (prec : int) (r : rep) : ComplexBall.t =
    let
      val p = #p r
    in
      List.foldl (fn (b, acc) => ComplexBall.mul prec (acc, blockEpsilon (prec, p, b)))
        ComplexBall.one (#blocks r)
    end

  fun rootNumber (prec : int) (r : rep) : ComplexBall.t =
    let
      val eps = epsilonFactor prec r
      val ab = ComplexBall.abs prec eps
    in
      ComplexBall.divide prec (eps, ComplexBall.fromRealBall ab)
    end

  fun detAtNegOne (prec : int) (r : rep) : ComplexBall.t =
    let
      val detRep = determinant r
    in
      case #blocks detRep of
        [BChar c] => evalScalar prec (charEvalNegOne c)
      | _ => ComplexBall.one
    end

  fun archimedeanRootNumberSign (isOdd : bool) : ComplexBall.t =
    if isOdd then ComplexBall.i else ComplexBall.one

  fun toString (r : rep) : string =
    let
      val pStr = IntInf.toString (#p r)
      fun fmtBlock (b : block) : string =
        case b of
          BChar c =>
            if #unitCond c = 0 then "UnramChar(p=" ^ pStr ^ ")"
            else "Char1D(p=" ^ pStr ^ ", cond=p^" ^ Int.toString (#unitCond c) ^ ")"
        | BSpecial {n, baseChar} =>
            "Sp(" ^ Int.toString n ^ ") (x) Char(cond=p^" ^ Int.toString (#unitCond baseChar) ^ ")"
        | BInducedQuad iq =>
            "Ind_{E/Q_" ^ pStr ^ "}(cond=pi^" ^ Int.toString (#condExp iq) ^ ")"
        | BGalois gr =>
            "GaloisRep(dim=" ^ Int.toString (#dim gr) ^ ", deg=" ^
            Int.toString (LocalField.degree (#localField gr)) ^ ")"
        | BUnramMat {frobMat, ...} =>
            "UnramWD(dim=" ^ Int.toString (Vector.length frobMat) ^ ")"
    in
      "WeilDeligne(Q_" ^ pStr ^ ", dim=" ^ Int.toString (dimension r) ^
      ", a=" ^ Int.toString (artinConductor r) ^
      ", sw=" ^ Int.toString (swanConductor r) ^ "): " ^
      String.concatWith " (+) " (List.map fmtBlock (#blocks r))
    end
end
