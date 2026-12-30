(* Divisors `Div(F)` and differentials `Omega_F` of algebraic function fields:
   divisor group arithmetic, principal/zero/pole/different/canonical divisors,
   differentials, exact local residues via series expansion, and the Cartier
   operator in positive characteristic.

   Implements: DIVISOR *)

structure Divisor :> DIVISOR =
struct
  structure C = FunFieldCoreInternal
  structure F = AlgFunField
  structure O = FunOrder
  structure P = Places

  (* Canonical sorted list of (place, nonzero coeff) pairs ordered by Places.compare. *)
  type 'a divisor = {
    field : 'a F.field,
    terms : ('a P.place * int) list
  }

  (* Differential w = coeff * dx in Omega_F. *)
  type 'a differential = {
    field : 'a F.field,
    coeff : 'a F.elt
  }

  (* ---- Canonicalization helpers ---- *)

  fun normalizeTerms (raw : ('a P.place * int) list) : ('a P.place * int) list =
    let
      fun insert ((pl, k), []) = if k = 0 then [] else [(pl, k)]
        | insert ((pl, k), (pl0, k0) :: rest) =
            if k = 0 then (pl0, k0) :: rest
            else
              case P.compare (pl, pl0) of
                LESS => (pl, k) :: (pl0, k0) :: rest
              | EQUAL =>
                  let val s = k + k0 in
                    if s = 0 then rest else (pl0, s) :: rest
                  end
              | GREATER => (pl0, k0) :: insert ((pl, k), rest)
    in
      List.foldl insert [] raw
    end

  fun mergeTerms (opFn : int * int -> int)
                 (xs : ('a P.place * int) list, ys : ('a P.place * int) list)
        : ('a P.place * int) list =
    let
      fun go ([], []) = []
        | go ((p, a) :: xs', []) =
            let val v = opFn (a, 0) in
              if v = 0 then go (xs', []) else (p, v) :: go (xs', [])
            end
        | go ([], (q, b) :: ys') =
            let val v = opFn (0, b) in
              if v = 0 then go ([], ys') else (q, v) :: go ([], ys')
            end
        | go ((p, a) :: xs', (q, b) :: ys') =
            case P.compare (p, q) of
              LESS =>
                let val v = opFn (a, 0) in
                  if v = 0 then go (xs', (q, b) :: ys') else (p, v) :: go (xs', (q, b) :: ys')
                end
            | GREATER =>
                let val v = opFn (0, b) in
                  if v = 0 then go ((p, a) :: xs', ys') else (q, v) :: go ((p, a) :: xs', ys')
                end
            | EQUAL =>
                let val v = opFn (a, b) in
                  if v = 0 then go (xs', ys') else (p, v) :: go (xs', ys')
                end
    in
      go (xs, ys)
    end

  (* ---- Divisor construction & inspection ---- *)

  fun zero (fld : 'a F.field) : 'a divisor = {field = fld, terms = []}

  fun fromPlace (pl : 'a P.place) : 'a divisor =
    {field = P.field pl, terms = [(pl, 1)]}

  fun fromList (fld : 'a F.field, ts : ('a P.place * int) list) : 'a divisor =
    {field = fld, terms = normalizeTerms ts}

  fun toList (d : 'a divisor) : ('a P.place * int) list = #terms d

  fun field (d : 'a divisor) : 'a F.field = #field d

  fun support (d : 'a divisor) : 'a P.place list = List.map #1 (#terms d)

  fun valuation (d : 'a divisor, pl : 'a P.place) : int =
    let
      fun find [] = 0
        | find ((q, k) :: rest) =
            case P.compare (pl, q) of
              LESS => 0
            | EQUAL => k
            | GREATER => find rest
    in
      find (#terms d)
    end

  fun degree (d : 'a divisor) : int =
    List.foldl (fn ((pl, k), acc) => acc + k * P.degree pl) 0 (#terms d)

  fun degreeOverBase (d : 'a divisor) : int =
    List.foldl (fn ((pl, k), acc) => acc + k * P.degreeOverBase pl) 0 (#terms d)

  fun isZero (d : 'a divisor) : bool = List.null (#terms d)

  fun isEffective (d : 'a divisor) : bool =
    List.all (fn (_, k) => k >= 0) (#terms d)

  fun equal (d1 : 'a divisor, d2 : 'a divisor) : bool =
    let
      fun go ([], []) = true
        | go ((p1, k1) :: r1, (p2, k2) :: r2) =
            k1 = k2 andalso P.equal (p1, p2) andalso go (r1, r2)
        | go _ = false
    in
      go (#terms d1, #terms d2)
    end

  fun compare (d1 : 'a divisor, d2 : 'a divisor) : order =
    let
      fun go ([], []) = EQUAL
        | go ([], _ :: _) = LESS
        | go (_ :: _, []) = GREATER
        | go ((p1, k1) :: r1, (p2, k2) :: r2) =
            case P.compare (p1, p2) of
              EQUAL =>
                (case Int.compare (k1, k2) of
                   EQUAL => go (r1, r2)
                 | ord => ord)
            | ord => ord
    in
      go (#terms d1, #terms d2)
    end

  fun leq (d1 : 'a divisor, d2 : 'a divisor) : bool =
    let
      fun go ([], []) = true
        | go ((_, a) :: xs, []) = a <= 0 andalso go (xs, [])
        | go ([], (_, b) :: ys) = 0 <= b andalso go ([], ys)
        | go ((p, a) :: xs, (q, b) :: ys) =
            case P.compare (p, q) of
              LESS => a <= 0 andalso go (xs, (q, b) :: ys)
            | GREATER => 0 <= b andalso go ((p, a) :: xs, ys)
            | EQUAL => a <= b andalso go (xs, ys)
    in
      go (#terms d1, #terms d2)
    end

  fun toString (d : 'a divisor) : string =
    case #terms d of
      [] => "0"
    | ts =>
        String.concatWith " + "
          (List.map (fn (pl, k) => Int.toString k ^ "*" ^ P.toString pl) ts)

  (* ---- Divisor arithmetic ---- *)

  fun add (d1 : 'a divisor, d2 : 'a divisor) : 'a divisor =
    {field = #field d1, terms = mergeTerms (fn (a, b) => a + b) (#terms d1, #terms d2)}

  fun sub (d1 : 'a divisor, d2 : 'a divisor) : 'a divisor =
    {field = #field d1, terms = mergeTerms (fn (a, b) => a - b) (#terms d1, #terms d2)}

  fun neg (d : 'a divisor) : 'a divisor =
    {field = #field d, terms = List.map (fn (p, k) => (p, ~k)) (#terms d)}

  fun scale (c : int, d : 'a divisor) : 'a divisor =
    if c = 0 then zero (#field d)
    else {field = #field d, terms = List.map (fn (p, k) => (p, c * k)) (#terms d)}

  fun gcd (d1 : 'a divisor, d2 : 'a divisor) : 'a divisor =
    {field = #field d1, terms = mergeTerms Int.min (#terms d1, #terms d2)}

  fun lcm (d1 : 'a divisor, d2 : 'a divisor) : 'a divisor =
    {field = #field d1, terms = mergeTerms Int.max (#terms d1, #terms d2)}

  fun effectivePart (d : 'a divisor) : 'a divisor =
    {field = #field d, terms = List.filter (fn (_, k) => k > 0) (#terms d)}

  fun polePart (d : 'a divisor) : 'a divisor =
    {field = #field d,
     terms = List.mapPartial (fn (p, k) => if k < 0 then SOME (p, ~k) else NONE) (#terms d)}

  fun finitePart (d : 'a divisor) : 'a divisor =
    {field = #field d, terms = List.filter (fn (p, _) => P.isFinite p) (#terms d)}

  fun infinitePart (d : 'a divisor) : 'a divisor =
    {field = #field d, terms = List.filter (fn (p, _) => P.isInfinite p) (#terms d)}

  (* ---- Principal, different, and canonical divisors ---- *)

  fun principalDivisor (fld : 'a F.field, a : 'a F.elt) : 'a divisor =
    fromList (fld, P.supportOfElement (fld, a))

  fun zeroDivisor (fld : 'a F.field, a : 'a F.elt) : 'a divisor =
    fromList (fld, P.zeros (fld, a))

  fun poleDivisor (fld : 'a F.field, a : 'a F.elt) : 'a divisor =
    fromList (fld, P.poles (fld, a))

  fun idealToDivisorTerms (fld : 'a F.field, idl : 'a O.ideal) : ('a P.place * int) list =
    let
      val ord = O.idealOrder idl
      val facs = O.idealFactor idl
      fun findPlace (pf : 'a O.prime_factor) : 'a P.place =
        let
          val candidates =
            if O.isInfinite ord then P.infinitePlaces fld
            else P.placesAbove (fld, #basePoly pf)
        in
          case List.find (fn pl => O.idealEqual (P.primeIdeal pl, #ideal pf)) candidates of
            SOME pl => pl
          | NONE => MathError.raiseError (MathError.Singular, "Divisor.divisorFromIdeals",
              "prime ideal not found among decomposed places")
        end
    in
      List.map (fn (pf, e) => (findPlace pf, e)) facs
    end

  fun divisorFromIdeals (fld : 'a F.field, idlFin : 'a O.ideal, idlInf : 'a O.ideal) : 'a divisor =
    fromList (fld, idealToDivisorTerms (fld, idlFin) @ idealToDivisorTerms (fld, idlInf))

  fun differentDivisor (fld : 'a F.field) : 'a divisor =
    let
      val ordFin = O.maximalOrderFinite fld
      val ordInf = O.maximalOrderInfinite fld
      val diffFin = O.different ordFin
      val diffInf = O.different ordInf
    in
      divisorFromIdeals (fld, diffFin, diffInf)
    end

  fun canonicalDivisor (fld : 'a F.field) : 'a divisor =
    let
      val diffD = differentDivisor fld
      val poleX = poleDivisor (fld, F.baseGen fld)
    in
      sub (diffD, scale (2, poleX))
    end

  (* ---- Differentials Omega_F, local residues, and Cartier operator ---- *)

  fun differential (fld : 'a F.field, a : 'a F.elt) : 'a differential =
    {field = fld, coeff = a}

  fun exactDifferential (fld : 'a F.field, a : 'a F.elt) : 'a differential =
    {field = fld, coeff = F.derivBase (fld, a)}

  fun differentialFromPair (fld : 'a F.field, a : 'a F.elt, b : 'a F.elt) : 'a differential =
    {field = fld, coeff = F.mul (fld, a, F.derivBase (fld, b))}

  fun differentialField (w : 'a differential) : 'a F.field = #field w
  fun differentialCoeff (w : 'a differential) : 'a F.elt = #coeff w
  fun differentialIsZero (w : 'a differential) : bool = F.isZero (#field w, #coeff w)

  fun differentialEqual (w1 : 'a differential, w2 : 'a differential) : bool =
    F.equal (#field w1, #coeff w1, #coeff w2)

  fun differentialAdd (w1 : 'a differential, w2 : 'a differential) : 'a differential =
    {field = #field w1, coeff = F.add (#field w1, #coeff w1, #coeff w2)}

  fun differentialSub (w1 : 'a differential, w2 : 'a differential) : 'a differential =
    {field = #field w1, coeff = F.sub (#field w1, #coeff w1, #coeff w2)}

  fun differentialNeg (w : 'a differential) : 'a differential =
    {field = #field w, coeff = F.neg (#field w, #coeff w)}

  fun differentialScale (a : 'a F.elt, w : 'a differential) : 'a differential =
    {field = #field w, coeff = F.mul (#field w, a, #coeff w)}

  fun differentialRatio (w1 : 'a differential, w2 : 'a differential) : 'a F.elt =
    F.divF (#field w1, #coeff w1, #coeff w2)

  fun divisorOfDifferential (w : 'a differential) : 'a divisor =
    let
      val fld = #field w
    in
      if F.isZero (fld, #coeff w) then
        MathError.raiseError (MathError.DivByZero, "Divisor.divisorOfDifferential",
          "divisor of zero differential is undefined")
      else
        add (principalDivisor (fld, #coeff w), canonicalDivisor fld)
    end

  (* Compute v_P(dx) locally at P without factoring the entire discriminant. *)
  fun dxValuationAt (pl : 'a P.place) : int =
    let
      val ord = P.order pl
      val diffIdl = O.different ord
      val pFacs = O.decomposePrime (ord, P.basePoly pl)
      val dVal =
        case List.find (fn pf => O.idealEqual (#ideal pf, P.primeIdeal pl)) pFacs of
          SOME pf => O.idealValuationAtPrime (pf, diffIdl)
        | NONE => MathError.raiseError (MathError.Singular, "Divisor.differentialValuation",
            "place prime ideal not found in decomposition")
    in
      if P.isInfinite pl then dVal - 2 * P.ramificationIndex pl
      else dVal
    end

  fun differentialValuation (w : 'a differential, pl : 'a P.place) : int =
    let
      val fld = #field w
    in
      if F.isZero (fld, #coeff w) then
        MathError.raiseError (MathError.DivByZero, "Divisor.differentialValuation",
          "valuation of zero differential is undefined")
      else
        P.valuation (pl, #coeff w) + dxValuationAt pl
    end

  fun residue (w : 'a differential, pl : 'a P.place) : 'a P.res_elt =
    let
      val fld = #field w
      val resCtx = P.residueFieldCtx pl
      val resR = #ring resCtx
    in
      if F.isZero (fld, #coeff w) then #zero resR
      else
        let
          val vf = P.valuation (pl, #coeff w)
          val vdx = dxValuationAt pl
          val vw = vf + vdx
        in
          if vw >= 0 then #zero resR
          else
            let
              val poleOrd = ~vw
              val fSer = P.expandAtPlace (pl, #coeff w, poleOrd + 1)
              val xElt = F.baseGen fld
              val vx = P.valuation (pl, xElt)
              val targetAbsX = 1 - vf
              val precX = Int.max (2, targetAbsX - vx + 2)
              val xSer = P.expandAtPlace (pl, xElt, precX)
              val dxSer = PowerSeries.deriv resR xSer
              val wSer = PowerSeries.mul resR (fSer, dxSer)
            in
              PowerSeries.coeff resR (wSer, ~1)
            end
        end
    end

  fun residueTrace (w : 'a differential, pl : 'a P.place) : 'a =
    P.residueTrace (pl, residue (w, pl))

  (* ---- Cartier operator C : Omega_F -> Omega_F in characteristic p > 0 ---- *)

  fun cartier (w : 'a differential) : 'a differential =
    let
      val fld = #field w
    in
      if not (F.isSeparable fld) then
        MathError.raiseError (MathError.Unsupported, "Divisor.cartier",
          "Cartier operator requires a separable function field")
      else
        case F.finiteFieldOpt fld of
          NONE =>
            MathError.raiseError (MathError.Unsupported, "Divisor.cartier",
              "Cartier operator requires a finite constant field of positive characteristic")
        | SOME ffCtx =>
            if F.isZero (fld, #coeff w) then w
            else
              let
                val bCtx = F.baseCtx fld
                val r = #ring bCtx
                val ktCtx = F.baseRatFuncCtx fld
                val pChar = #prime ffCtx
                val pInt = IntInf.toInt pChar
                val degExt = #degree ffCtx
                val n = F.degree fld
                val y = F.gen fld
                val yp = F.pow (fld, y, pChar)
                (* Basis {1, y^p, ..., y^((n-1)*p)} of F over K(x) *)
                val basisMat =
                  let
                    fun build (j, cur, acc) =
                      if j >= n then Vector.fromList (List.rev acc)
                      else build (j + 1, F.mul (fld, cur, yp), F.toCoeffs (fld, cur) :: acc)
                  in
                    build (0, F.one fld, [])
                  end
                val zCoeffs = F.toCoeffs (fld, #coeff w)
                val cVec =
                  case MatCtx.solveOpt ktCtx (basisMat, Vector.fromList [zCoeffs]) of
                    SOME sol => Vector.sub (sol, 0)
                  | NONE => MathError.raiseError (MathError.Singular, "Divisor.cartier",
                      "separating basis {y^(j*p)} is singular")
                (* For each c_j(x) = a_j(x) / b_j(x) = (a_j(x) * b_j(x)^(p-1)) / b_j(x)^p:
                   extract coefficients of x^(m*p + p - 1) and take p-th roots via Frobenius^(degExt-1). *)
                fun invFrob (c : 'a) : 'a = #frobenius ffCtx (c, degExt - 1)
                fun transformCoeff (rf : 'a RatFunc.rfrac) : 'a RatFunc.rfrac =
                  if C.rfracIsZero rf then C.rfracZero bCtx
                  else
                    let
                      val aPoly = RatFunc.numerator rf
                      val bPoly = RatFunc.denominator rf
                      val bPowPm1 = C.polyPow r (bPoly, pInt - 1)
                      val numPoly = PolyCtx.mul r (aPoly, bPowPm1)
                      val degN = PolyCtx.degree numPoly
                      val maxM = if degN < pInt - 1 then ~1 else (degN - (pInt - 1)) div pInt
                      val qPoly =
                        if maxM < 0 then C.emptyPoly ()
                        else
                          PolyCtx.normalize r (Vector.tabulate (maxM + 1, fn m =>
                            invFrob (Vector.sub (numPoly, m * pInt + (pInt - 1)))))
                    in
                      RatFunc.make bCtx (qPoly, bPoly)
                    end
                val newCoeffs = Vector.map transformCoeff cVec
              in
                {field = fld, coeff = F.fromCoeffs (fld, newCoeffs)}
              end
    end

  fun cartierPower (w : 'a differential, k : int) : 'a differential =
    if k < 0 then
      MathError.raiseError (MathError.Domain, "Divisor.cartierPower",
        "Cartier iterate exponent must be >= 0")
    else
      let
        fun go (i, cur) = if i >= k then cur else go (i + 1, cartier cur)
      in
        go (0, w)
      end
end
