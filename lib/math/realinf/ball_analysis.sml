(* Arbitrary-precision numerical integration, infinite sums and products,
   limit and asymptotic extrapolation, numerical differentiation, continued
   fractions, and real root finding on `RealBall.t` / `ComplexBall.t`.

   Implements PARI/GP `sums` routines: Takahasi-Mori / Molin double-exponential
   quadrature, certified Gauss-Legendre, Cauchy contour integration,
   oscillatory zero-to-zero quadrature, Romberg extrapolation, CVZ alternating
   summation, van Wijngaarden condensation, Euler-Maclaurin, Abel-Plana,
   Lagrange, Monien, Sidi, exact rational sums & products, prime zeta Euler
   sums & products, Zagier limit & asymptotic extrapolation, Fornberg
   numerical derivatives, Brent/Dekker root finding, QD continued fractions, and
   Cauchy-DFT Laurent series. *)

structure BallAnalysis :> BALL_ANALYSIS =
struct
  type 'a approx = {
    value : 'a,
    rigor : MathError.rigor
  }

  datatype endpoint =
      Finite of RealBall.t
    | PosInf
    | NegInf
    | SingFinite of {point : RealBall.t, alpha : RealBall.t}
    | ExpDecay of {sign : int, rate : RealBall.t}

  datatype de_kind =
      DeTanhSinh
    | DeExpSinh
    | DeExpExp
    | DeSinhSinh
    | DeSinh

  type de_table = {
    kind : de_kind,
    prec : int,
    h : RealBall.t,
    x0 : RealBall.t,
    w0 : RealBall.t,
    xp : RealBall.t vector,
    wp : RealBall.t vector,
    xm : RealBall.t vector,
    wm : RealBall.t vector
  }

  datatype intnum_plan =
      PlanZero
    | PlanNegate of intnum_plan
    | PlanFinite of {a : RealBall.t, b : RealBall.t, tab : de_table}
    | PlanSingLeft of {a : RealBall.t, alpha : RealBall.t, b : RealBall.t, tab : de_table}
    | PlanSemiInf of {a : RealBall.t, signDir : int, scale : RealBall.t, tab : de_table}
    | PlanFullInf of {scale : RealBall.t, tab : de_table}
    | PlanAdd of intnum_plan * intnum_plan

  type intnum_tab = {
    prec : int,
    aSpec : endpoint,
    bSpec : endpoint,
    plan : intnum_plan
  }

  type gauss_tab = {
    prec : int,
    nodesWeights : (RealBall.t * RealBall.t) vector
  }

  type intfunc_tab = {
    prec : int,
    aSpec : endpoint,
    bSpec : endpoint,
    h : RealBall.t,
    x0 : RealBall.t,
    w0f : ComplexBall.t,
    xp : RealBall.t vector,
    wpf : ComplexBall.t vector,
    xm : RealBall.t vector,
    wmf : ComplexBall.t vector
  }

  datatype sumnum_kind =
      SumEulerMaclaurin of {
        d : RealBall.t,
        nCut : int,
        weights : RealBall.t vector,
        asymp : RealBall.t option,
        intTab : intnum_tab
      }
    | SumAbelPlana of {
        nodes : RealBall.t vector,
        weights : RealBall.t vector,
        asymp : RealBall.t option,
        intTab : intnum_tab
      }
    | SumLagrange of {
        alpha : RealBall.t,
        workPrec : int,
        weights : RealBall.t vector,
        isAlpha2 : bool
      }
    | SumMonien of {
        workPrec : int,
        nodes : RealBall.t vector,
        weights : RealBall.t vector
      }

  type sumnum_tab = {
    prec : int,
    kind : sumnum_kind
  }

  type cf_tab = {
    c1 : RealBall.t,
    cs : RealBall.t vector
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val z3 : IntInf.int = IntInf.fromInt 3
  val z4 : IntInf.int = IntInf.fromInt 4
  val z6 : IntInf.int = IntInf.fromInt 6

  val halfBall : RealBall.t = RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt ~1))
  val twoBall : RealBall.t = RealBall.fromInt 2

  val checkPrec = BallQuadInternal.checkPrec
  val realMagUpper = BallQuadInternal.realMagUpper
  val realMagLower = BallQuadInternal.realMagLower
  val complexMagUpper = BallQuadInternal.complexMagUpper

  fun realApprox64 (x : RealBall.t) : real =
    BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid x)

  fun factIntInf (n : int) : IntInf.int =
    let
      fun loop (k, acc) =
        if Int.> (k, n) then acc
        else loop (Int.+ (k, 1), IntInf.* (acc, IntInf.fromInt k))
    in
      loop (2, z1)
    end

  fun realBallIsZeroTol (wp : int, x : RealBall.t) : bool =
    RealBall.isZero x orelse
    (RealBall.containsZero x andalso
     Mag.compare (realMagUpper x, Mag.from2Exp (IntInf.fromInt (Int.~ wp))) <> GREATER)

  fun complexBallIsZeroTol (wp : int, z : ComplexBall.t) : bool =
    ComplexBall.isZero z orelse
    (ComplexBall.containsZero z andalso
     Mag.compare (complexMagUpper z, Mag.from2Exp (IntInf.fromInt (Int.~ wp))) <> GREATER)

  (* ---- Double-exponential quadrature tables (Takahasi-Mori / Molin) ---- *)

  fun deInitStart (prec : int, m : int, tune : real) : RealBall.t * int =
    let
      val d = Real.max (4.0, Real.fromInt prec * 0.3010299956639812)
      val n0 = Real.ceil (d * Math.ln d / tune)
      val nBase = Int.max (16, n0)
      val nh = Math.ln (2.0 * Real.fromInt nBase * 3.1415926535897932 / Math.ln (Real.fromInt nBase))
      val h0 = nh / Real.fromInt nBase
      fun pow2Shift (k, x, n) =
        if Int.<= (k, 0) then (x, n)
        else pow2Shift (Int.- (k, 1), 0.5 * x, Int.* (2, n))
      val (hReal, nTot) = pow2Shift (m, h0, nBase)
      val hBall = RealBall.fromBigFloat (BigFloat.fromRealExact hReal)
    in
      (hBall, Int.min (200000, Int.* (3, nTot)))
    end

  (* phi(t) = tanh((pi/2)*sinh(t)); stores delta_k = 1 - phi(kh) in xp and phi'(kh) in wp *)
  fun initTanhSinhTable (wp : int, m : int) : de_table =
    let
      val (h, maxK) = deInitStart (wp, m, 1.86)
      val piR = RealConst.pi wp
      val halfPi = RealConst.halfPi wp
      val eH = RealElem.exp wp h
      val eInv = RealElem.exp wp (RealBall.neg h)
      val thresh = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
      fun loop (k, ek, eik, deltas, weights) =
        if Int.> (k, maxK) then (List.rev deltas, List.rev weights)
        else
          let
            val ct = RealBall.mul2Exp (RealBall.add wp (ek, eik), IntInf.fromInt ~1)
            val st = RealBall.sub wp (ek, ct)
            val expSt = RealElem.exp wp st
            val denom = RealBall.add wp (expSt, RealBall.one)
            val delta = RealBall.divide wp (twoBall, denom)
            val oneMinusX2 = RealBall.mul wp (delta, RealBall.sub wp (twoBall, delta))
            val w = RealBall.mul2Exp (RealBall.mul wp (ct, oneMinusX2), IntInf.fromInt ~1)
          in
            if k >= 4 andalso
               Mag.compare (realMagUpper delta, thresh) <> GREATER andalso
               Mag.compare (realMagUpper w, thresh) <> GREATER then
              (List.rev (delta :: deltas), List.rev (w :: weights))
            else
              loop (Int.+ (k, 1), RealBall.mul wp (ek, eH), RealBall.mul wp (eik, eInv),
                    delta :: deltas, w :: weights)
          end
      val (ds, ws) = loop (1, RealBall.mul wp (piR, eH), RealBall.mul wp (piR, eInv), [], [])
    in
      {kind = DeTanhSinh,
       prec = wp,
       h = h,
       x0 = RealBall.one,
       w0 = halfPi,
       xp = Vector.fromList ds,
       wp = Vector.fromList ws,
       xm = Vector.fromList [],
       wm = Vector.fromList []}
    end

  (* phi(t) = exp(2*sinh(t)) on (0, +oo) *)
  fun initExpSinhTable (wp : int, m : int) : de_table =
    let
      val (h, maxK) = deInitStart (wp, m, 1.05)
      val eH = RealElem.exp wp h
      val eInv = RealElem.exp wp (RealBall.neg h)
      val thresh = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
      fun loop (k, et, eti, xps, wps, xms, wms) =
        if Int.> (k, maxK) then
          (List.rev xps, List.rev wps, List.rev xms, List.rev wms)
        else
          let
            val sumE = RealBall.add wp (et, eti)
            val diffE = RealBall.sub wp (et, eti)
            val xp = RealElem.exp wp diffE
            val xm = RealBall.inv wp xp
            val wpK = RealBall.mul wp (xp, sumE)
            val wmK = RealBall.mul wp (xm, sumE)
          in
            if k >= 4 andalso Mag.compare (realMagUpper xm, thresh) <> GREATER andalso
               Mag.compare (realMagUpper wmK, thresh) <> GREATER then
              (List.rev (xp :: xps), List.rev (wpK :: wps),
               List.rev (xm :: xms), List.rev (wmK :: wms))
            else
              loop (Int.+ (k, 1), RealBall.mul wp (et, eH), RealBall.mul wp (eti, eInv),
                    xp :: xps, wpK :: wps, xm :: xms, wmK :: wms)
          end
      val (xps, wps, xms, wms) = loop (1, eH, eInv, [], [], [], [])
    in
      {kind = DeExpSinh,
       prec = wp,
       h = h,
       x0 = RealBall.one,
       w0 = twoBall,
       xp = Vector.fromList xps,
       wp = Vector.fromList wps,
       xm = Vector.fromList xms,
       wm = Vector.fromList wms}
    end

  (* phi(t) = exp(t - exp(-t)) on (0, +oo) for exp(-rate * x) *)
  fun initExpExpTable (wp : int, m : int) : de_table =
    let
      val (h, maxK) = deInitStart (wp, m, 1.76)
      val eH = RealElem.exp wp h
      val eInv = RealElem.exp wp (RealBall.neg h)
      val thresh = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
      val ln2R = 0.6931471805599453
      val x0 = RealElem.exp wp RealBall.negOne
      val w0 = RealBall.mul2Exp (x0, z1)
      fun loop (k, et, eti, xps, wps, xms, wms) =
        if Int.> (k, maxK) then
          (List.rev xps, List.rev wps, List.rev xms, List.rev wms)
        else
          let
            val kh = RealBall.mul wp (RealBall.fromInt k, h)
            val xp = RealElem.exp wp (RealBall.sub wp (kh, et))
            val xm = RealElem.exp wp (RealBall.neg (RealBall.add wp (kh, eti)))
            val wpK = RealBall.mul wp (xp, RealBall.add wp (RealBall.one, et))
            val wmK = RealBall.mul wp (xm, RealBall.add wp (RealBall.one, eti))
            val wpBits = case Mag.toManExp (realMagUpper wpK) of
                           SOME {exp, ...} => IntInf.toInt exp
                         | NONE => 0
            val xpLimit = ln2R * Real.fromInt (Int.+ (Int.+ (wp, wpBits), 16)) + 1.0
          in
            if k >= 4 andalso
               Mag.compare (realMagUpper xm, thresh) <> GREATER andalso
               realApprox64 xp > xpLimit then
              (List.rev (xp :: xps), List.rev (wpK :: wps),
               List.rev (xm :: xms), List.rev (wmK :: wms))
            else
              loop (Int.+ (k, 1), RealBall.mul wp (et, eInv), RealBall.mul wp (eti, eH),
                    xp :: xps, wpK :: wps, xm :: xms, wmK :: wms)
          end
      val (xps, wps, xms, wms) = loop (1, eInv, eH, [], [], [], [])
    in
      {kind = DeExpExp,
       prec = wp,
       h = h,
       x0 = x0,
       w0 = w0,
       xp = Vector.fromList xps,
       wp = Vector.fromList wps,
       xm = Vector.fromList xms,
       wm = Vector.fromList wms}
    end

  (* phi(t) = sinh(sinh(t)) on (-oo, +oo) *)
  fun initSinhSinhTable (wp : int, m : int) : de_table =
    let
      val (h, maxK) = deInitStart (wp, m, 0.666)
      val eH = RealElem.exp wp h
      val eInv = RealElem.exp wp (RealBall.neg h)
      val thresh = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (wp, 16))))
      fun loop (k, et, eti, xps, wps) =
        if Int.> (k, maxK) then (List.rev xps, List.rev wps)
        else
          let
            val ct = RealBall.mul2Exp (RealBall.add wp (et, eti), IntInf.fromInt ~1)
            val st = RealBall.sub wp (et, ct)
            val ext = RealElem.exp wp st
            val exu = RealBall.inv wp ext
            val xp = RealBall.mul2Exp (RealBall.sub wp (ext, exu), IntInf.fromInt ~1)
            val wpK = RealBall.mul2Exp (RealBall.mul wp (ct, RealBall.add wp (ext, exu)), IntInf.fromInt ~1)
            val decay = Mag.divide (realMagUpper wpK, Mag.max (Mag.one, Mag.sqr (realMagLower xp)))
          in
            if k >= 4 andalso Mag.compare (decay, thresh) <> GREATER then
              (List.rev (xp :: xps), List.rev (wpK :: wps))
            else
              loop (Int.+ (k, 1), RealBall.mul wp (et, eH), RealBall.mul wp (eti, eInv),
                    xp :: xps, wpK :: wps)
          end
      val (xps, wps) = loop (1, eH, eInv, [], [])
    in
      {kind = DeSinhSinh,
       prec = wp,
       h = h,
       x0 = RealBall.zero,
       w0 = RealBall.one,
       xp = Vector.fromList xps,
       wp = Vector.fromList wps,
       xm = Vector.fromList [],
       wm = Vector.fromList []}
    end

  (* phi(t) = 2*sinh(t) on (-oo, +oo) for exp(-rate * |x|) *)
  fun initSinhTable (wp : int, m : int) : de_table =
    let
      val (h, maxK) = deInitStart (wp, m, 1.0)
      val eH = RealElem.exp wp h
      val eInv = RealElem.exp wp (RealBall.neg h)
      val ln2R = 0.6931471805599453
      fun loop (k, et, eti, xps, wps) =
        if Int.> (k, maxK) then (List.rev xps, List.rev wps)
        else
          let
            val xp = RealBall.sub wp (et, eti)
            val wpK = RealBall.add wp (et, eti)
            val wpBits = case Mag.toManExp (realMagUpper wpK) of
                           SOME {exp, ...} => IntInf.toInt exp
                         | NONE => 0
            val xpLimit = ln2R * Real.fromInt (Int.+ (Int.+ (wp, wpBits), 16)) + 1.0
          in
            if k >= 4 andalso realApprox64 xp > xpLimit then
              (List.rev (xp :: xps), List.rev (wpK :: wps))
            else
              loop (Int.+ (k, 1), RealBall.mul wp (et, eH), RealBall.mul wp (eti, eInv),
                    xp :: xps, wpK :: wps)
          end
      val (xps, wps) = loop (1, eH, eInv, [], [])
    in
      {kind = DeSinh,
       prec = wp,
       h = h,
       x0 = RealBall.zero,
       w0 = twoBall,
       xp = Vector.fromList xps,
       wp = Vector.fromList wps,
       xm = Vector.fromList [],
       wm = Vector.fromList []}
    end

  fun validateEndpoint (oper : string, ep : endpoint) : unit =
    case ep of
      Finite x =>
        if not (RealBall.isFinite x) then
          MathError.raiseError (MathError.Domain, oper, "non-finite endpoint")
        else ()
    | PosInf => ()
    | NegInf => ()
    | SingFinite {point, alpha} =>
        if not (RealBall.isFinite point) orelse not (RealBall.isFinite alpha) then
          MathError.raiseError (MathError.Domain, oper, "non-finite singular endpoint")
        else if RealBall.le (alpha, RealBall.negOne) <> RealBall.SurelyFalse then
          MathError.raiseError (MathError.Domain, oper, "singularity exponent must satisfy alpha > -1")
        else ()
    | ExpDecay {sign, rate} =>
        if sign = 0 orelse not (RealBall.isFinite rate) orelse not (RealBall.isPositive rate) then
          MathError.raiseError (MathError.Domain, oper, "ExpDecay requires nonzero sign and positive rate")
        else ()

  fun isLeftInf (ep : endpoint) : bool =
    case ep of
      NegInf => true
    | ExpDecay {sign, ...} => Int.< (sign, 0)
    | _ => false

  fun isRightInf (ep : endpoint) : bool =
    case ep of
      PosInf => true
    | ExpDecay {sign, ...} => Int.> (sign, 0)
    | _ => false

  fun isAnyInf (ep : endpoint) : bool =
    isLeftInf ep orelse isRightInf ep

  fun finitePointOf (ep : endpoint) : RealBall.t =
    case ep of
      Finite x => x
    | SingFinite {point, ...} => point
    | _ => RealBall.zero

  fun buildDePlan (wp : int, m : int, a : endpoint, b : endpoint) : intnum_plan =
    if isAnyInf a andalso isAnyInf b then
      case (a, b) of
        (NegInf, NegInf) => PlanZero
      | (PosInf, PosInf) => PlanZero
      | (PosInf, NegInf) => PlanNegate (buildDePlan (wp, m, NegInf, PosInf))
      | (ExpDecay {sign = s1, ...}, ExpDecay {sign = s2, ...}) =>
          if Int.> (s1, 0) andalso Int.< (s2, 0) then PlanNegate (buildDePlan (wp, m, b, a))
          else if Int.> (s1, 0) andalso Int.> (s2, 0) then PlanZero
          else if Int.< (s1, 0) andalso Int.< (s2, 0) then PlanZero
          else
            let
              val r1 = case a of ExpDecay {rate, ...} => rate | _ => RealBall.one
              val r2 = case b of ExpDecay {rate, ...} => rate | _ => RealBall.one
            in
              if RealBall.eq (r1, r2) = RealBall.SurelyTrue then
                PlanFullInf {scale = RealBall.inv wp r1, tab = initSinhTable (wp, m)}
              else
                PlanAdd (buildDePlan (wp, m, a, Finite RealBall.zero),
                         buildDePlan (wp, m, Finite RealBall.zero, b))
            end
      | (NegInf, PosInf) =>
          PlanFullInf {scale = RealBall.one, tab = initSinhSinhTable (wp, m)}
      | (ExpDecay {sign = s1, ...}, PosInf) =>
          if Int.> (s1, 0) then PlanZero
          else PlanAdd (buildDePlan (wp, m, a, Finite RealBall.zero),
                        buildDePlan (wp, m, Finite RealBall.zero, b))
      | (NegInf, ExpDecay {sign = s2, ...}) =>
          if Int.< (s2, 0) then PlanZero
          else PlanAdd (buildDePlan (wp, m, a, Finite RealBall.zero),
                        buildDePlan (wp, m, Finite RealBall.zero, b))
      | (PosInf, ExpDecay {sign = s2, ...}) =>
          if Int.> (s2, 0) then PlanZero else PlanNegate (buildDePlan (wp, m, b, a))
      | (ExpDecay {sign = s1, ...}, NegInf) =>
          if Int.< (s1, 0) then PlanZero else PlanNegate (buildDePlan (wp, m, b, a))
      | _ => PlanZero
    else if isAnyInf a then
      PlanNegate (buildDePlan (wp, m, b, a))
    else if isAnyInf b then
      let
        val signDir = if isRightInf b then 1 else ~1
      in
        case a of
          SingFinite {point, alpha} =>
            let
              val splitPt = if Int.> (signDir, 0) then RealBall.add wp (point, RealBall.one)
                            else RealBall.sub wp (point, RealBall.one)
            in
              PlanAdd (PlanSingLeft {a = point, alpha = alpha, b = splitPt, tab = initTanhSinhTable (wp, m)},
                       buildDePlan (wp, m, Finite splitPt, b))
            end
        | Finite pt =>
            (case b of
               PosInf => PlanSemiInf {a = pt, signDir = 1, scale = RealBall.one, tab = initExpSinhTable (wp, m)}
             | NegInf => PlanSemiInf {a = pt, signDir = ~1, scale = RealBall.one, tab = initExpSinhTable (wp, m)}
             | ExpDecay {sign, rate} =>
                 PlanSemiInf {a = pt, signDir = if Int.> (sign, 0) then 1 else ~1,
                              scale = RealBall.inv wp rate, tab = initExpExpTable (wp, m)}
             | _ => PlanZero)
        | _ => PlanZero
      end
    else
      case (a, b) of
        (Finite x1, Finite x2) =>
          if RealBall.eq (x1, x2) = RealBall.SurelyTrue then PlanZero
          else PlanFinite {a = x1, b = x2, tab = initTanhSinhTable (wp, m)}
      | (SingFinite {point = p1, alpha = al1}, Finite x2) =>
          if RealBall.eq (p1, x2) = RealBall.SurelyTrue then PlanZero
          else PlanSingLeft {a = p1, alpha = al1, b = x2, tab = initTanhSinhTable (wp, m)}
      | (Finite x1, SingFinite {point = p2, alpha = al2}) =>
          if RealBall.eq (x1, p2) = RealBall.SurelyTrue then PlanZero
          else PlanNegate (PlanSingLeft {a = p2, alpha = al2, b = x1, tab = initTanhSinhTable (wp, m)})
      | (SingFinite {point = p1, alpha = al1}, SingFinite {point = p2, alpha = al2}) =>
          if RealBall.eq (p1, p2) = RealBall.SurelyTrue then PlanZero
          else
            let
              val midPt = RealBall.mul2Exp (RealBall.add wp (p1, p2), IntInf.fromInt ~1)
            in
              PlanAdd (PlanSingLeft {a = p1, alpha = al1, b = midPt, tab = initTanhSinhTable (wp, m)},
                       PlanNegate (PlanSingLeft {a = p2, alpha = al2, b = midPt, tab = initTanhSinhTable (wp, m)}))
            end
      | _ => PlanZero

  fun intNumInit (prec : int) (a : endpoint, b : endpoint, mOpt : int option) : intnum_tab =
    let
      val () = checkPrec ("intNumInit", prec)
      val () = validateEndpoint ("intNumInit", a)
      val () = validateEndpoint ("intNumInit", b)
      val m = case mOpt of
                NONE => 0
              | SOME mv =>
                  if Int.< (mv, 0) orelse Int.> (mv, 12) then
                    MathError.raiseError (MathError.Domain, "intNumInit", "refinement level m must be in [0, 12]")
                  else mv
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
    in
      {prec = prec, aSpec = a, bSpec = b, plan = buildDePlan (wp, m, a, b)}
    end

  fun evalDePlan (wp : int, f : int -> ComplexBall.t -> ComplexBall.t, plan : intnum_plan) : ComplexBall.t =
    case plan of
      PlanZero => ComplexBall.zero
    | PlanNegate p => ComplexBall.neg (evalDePlan (wp, f, p))
    | PlanAdd (p1, p2) => ComplexBall.add wp (evalDePlan (wp, f, p1), evalDePlan (wp, f, p2))
    | PlanFinite {a, b, tab} =>
        let
          val mid = RealBall.mul2Exp (RealBall.add wp (a, b), IntInf.fromInt ~1)
          val half = RealBall.mul2Exp (RealBall.sub wp (b, a), IntInf.fromInt ~1)
          val s0 = ComplexBall.scale wp (#w0 tab, f wp (ComplexBall.fromRealBall mid))
          val ds = #xp tab
          val ws = #wp tab
          val n = Vector.length ds
          fun loop (k, acc) =
            if Int.>= (k, n) then acc
            else
              let
                val delta = Vector.sub (ds, k)
                val step = RealBall.mul wp (half, delta)
                val xR = RealBall.sub wp (b, step)
                val xL = RealBall.add wp (a, step)
                val vR = f wp (ComplexBall.fromRealBall xR)
                val vL = f wp (ComplexBall.fromRealBall xL)
                val term = ComplexBall.scale wp (Vector.sub (ws, k), ComplexBall.add wp (vR, vL))
              in
                loop (Int.+ (k, 1), ComplexBall.add wp (acc, term))
              end
          val total = loop (0, s0)
        in
          ComplexBall.mul wp (ComplexBall.fromRealBall half, ComplexBall.scale wp (#h tab, total))
        end
    | PlanSingLeft {a, alpha, b, tab} =>
        let
          val ea = RealBall.inv wp (RealBall.add wp (RealBall.one, alpha))
          val span = RealBall.sub wp (b, a)
          val ba = RealBall.divide wp (span, RealElem.pow wp (twoBall, ea))
          val aZero = RealBall.isZero a
          val aUpper = realMagUpper (RealBall.abs a)
          val tailThresh = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (wp, 2))))
          fun evalSingNode (dOff : RealBall.t, denom : RealBall.t, wk : RealBall.t) : ComplexBall.t =
            let
              val (wpNode, x) =
                if aZero then (wp, dOff)
                else
                  let
                    val dAbs = RealBall.abs dOff
                    val dLo = Mag.subLower (BigFloat.magLower (RealBall.mid dAbs), RealBall.rad dAbs)
                    val ratio = Mag.divide (aUpper, Mag.max (dLo, Mag.from2Exp (IntInf.fromInt ~20000)))
                    val gapBits = case Mag.toManExp ratio of
                                    SOME {exp, ...} => Int.max (0, IntInf.toInt exp)
                                  | NONE => 0
                    val wpN = if Int.<= (gapBits, Int.- (wp, 24)) then wp
                              else Int.min (BigFloat.maxPrecBits, Int.+ (Int.+ (wp, gapBits), 32))
                  in
                    (wpN, RealBall.add wpN (a, dOff))
                  end
              val fx = f wpNode (ComplexBall.fromRealBall x)
            in
              if not (ComplexBall.isFinite fx) andalso RealBall.overlaps (x, a) andalso
                 Mag.compare (realMagUpper wk, tailThresh) <> GREATER then
                ComplexBall.zero
              else
                ComplexBall.scale wp (RealBall.divide wp (dOff, denom), fx)
            end
          val s0 = ComplexBall.scale wp (#w0 tab, evalSingNode (ba, RealBall.one, #w0 tab))
          val ds = #xp tab
          val ws = #wp tab
          val n = Vector.length ds
          fun loop (k, acc) =
            if Int.>= (k, n) then acc
            else
              let
                val delta = Vector.sub (ds, k)
                val wk = Vector.sub (ws, k)
                val p = RealBall.sub wp (twoBall, delta)
                val m = delta
                val bp = RealBall.mul wp (ba, RealElem.pow wp (p, ea))
                val bm = RealBall.mul wp (ba, RealElem.pow wp (m, ea))
                val sp = evalSingNode (bp, p, wk)
                val sm = evalSingNode (bm, m, wk)
                val term = ComplexBall.scale wp (wk, ComplexBall.add wp (sp, sm))
              in
                loop (Int.+ (k, 1), ComplexBall.add wp (acc, term))
              end
          val total = loop (0, s0)
        in
          ComplexBall.scale wp (RealBall.mul wp (#h tab, ea), total)
        end
    | PlanSemiInf {a, signDir, scale, tab} =>
        let
          val sgnB = RealBall.fromInt signDir
          fun mapX u =
            let
              val su = RealBall.mul wp (RealBall.mul wp (sgnB, scale), u)
            in
              RealBall.add wp (a, su)
            end
          val x0 = mapX (#x0 tab)
          val s0 = ComplexBall.scale wp (#w0 tab, f wp (ComplexBall.fromRealBall x0))
          val xps = #xp tab
          val wps = #wp tab
          val xms = #xm tab
          val wms = #wm tab
          val n = Vector.length xps
          fun loop (k, acc) =
            if Int.>= (k, n) then acc
            else
              let
                val fp = f wp (ComplexBall.fromRealBall (mapX (Vector.sub (xps, k))))
                val fm = f wp (ComplexBall.fromRealBall (mapX (Vector.sub (xms, k))))
                val t = ComplexBall.add wp (ComplexBall.scale wp (Vector.sub (wps, k), fp),
                                            ComplexBall.scale wp (Vector.sub (wms, k), fm))
              in
                loop (Int.+ (k, 1), ComplexBall.add wp (acc, t))
              end
          val total = loop (0, s0)
          val fac = RealBall.mul wp (RealBall.mul wp (sgnB, scale), #h tab)
        in
          ComplexBall.scale wp (fac, total)
        end
    | PlanFullInf {scale, tab} =>
        let
          val x0 = RealBall.mul wp (scale, #x0 tab)
          val s0 = ComplexBall.scale wp (#w0 tab, f wp (ComplexBall.fromRealBall x0))
          val xps = #xp tab
          val wps = #wp tab
          val n = Vector.length xps
          fun loop (k, acc) =
            if Int.>= (k, n) then acc
            else
              let
                val xScaled = RealBall.mul wp (scale, Vector.sub (xps, k))
                val fp = f wp (ComplexBall.fromRealBall xScaled)
                val fm = f wp (ComplexBall.fromRealBall (RealBall.neg xScaled))
                val t = ComplexBall.scale wp (Vector.sub (wps, k), ComplexBall.add wp (fp, fm))
              in
                loop (Int.+ (k, 1), ComplexBall.add wp (acc, t))
              end
          val total = loop (0, s0)
        in
          ComplexBall.scale wp (RealBall.mul wp (scale, #h tab), total)
        end

  fun intNum (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                           a : endpoint, b : endpoint, tabOpt : intnum_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("intNum", prec)
      val () = validateEndpoint ("intNum", a)
      val () = validateEndpoint ("intNum", b)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val tab = case tabOpt of
                  SOME t => t
                | NONE => intNumInit prec (a, b, NONE)
      val planUse =
        case tabOpt of
          NONE => #plan tab
        | SOME _ =>
            if Int.>= (#prec tab, prec) then #plan tab
            else buildDePlan (wp, 0, a, b)
      val res = evalDePlan (wp, f, planUse)
    in
      {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
    end

  (* ---- Gauss-Legendre quadrature ---- *)

  val legendrePAndDeriv = BallQuadInternal.legendrePAndDeriv
  val evalGaussRule = BallQuadInternal.evalGaussRule

  fun intNumGaussInit (prec : int) (nOpt : int option) : gauss_tab =
    let
      val () = checkPrec ("intNumGaussInit", prec)
      val n = case nOpt of
                NONE => Int.max (16, Int.quot (Int.+ (prec, 2), 3))
              | SOME nv =>
                  if Int.<= (nv, 0) orelse Int.> (nv, 4096) then
                    MathError.raiseError (MathError.Domain, "intNumGaussInit", "point count must be in [1, 4096]")
                  else nv
    in
      {prec = prec, nodesWeights = BallQuadInternal.getGaussLegendre (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32)), n)}
    end

  fun intNumGauss (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                                a : ComplexBall.t, b : ComplexBall.t,
                                tabOpt : gauss_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("intNumGauss", prec)
    in
      if not (ComplexBall.isFinite a) orelse not (ComplexBall.isFinite b) then
        MathError.raiseError (MathError.Domain, "intNumGauss", "endpoints must be finite")
      else
        case tabOpt of
          SOME tab =>
            let
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
              val res = evalGaussRule (wp, #nodesWeights tab, f, a, b)
            in
              {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
            end
        | NONE =>
            let
              val tol = Int.max (8, Int.- (prec, 8))
              val opts : BallCalc.quad_opts = {
                relTolBits = tol,
                absTolBits = tol,
                maxEvals = 16384,
                maxDepth = 16
              }
              val cert = BallCalc.integrateComplex prec opts (f, a, b)
            in
              if ComplexBall.isFinite cert then
                {value = cert, rigor = MathError.Certified}
              else
                let
                  val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
                  val tab = intNumGaussInit wp NONE
                  val res = evalGaussRule (wp, #nodesWeights tab, f, a, b)
                in
                  {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
                end
            end
    end

  fun intCirc (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                            center : ComplexBall.t, radius : RealBall.t,
                            tabOpt : intnum_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("intCirc", prec)
    in
      if not (ComplexBall.isFinite center) orelse not (RealBall.isFinite radius) orelse
         not (RealBall.isPositive radius) then
        MathError.raiseError (MathError.Domain, "intCirc", "center must be finite and radius positive")
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
          val halfR = RealBall.mul2Exp (radius, IntInf.fromInt ~1)
          fun integrand p t =
            let
              val w = ComplexElem.expPiI p t
              val z = ComplexBall.add p (center, ComplexBall.scale p (radius, w))
              val fw = f p z
            in
              ComplexBall.scale p (halfR, ComplexBall.mul p (w, fw))
            end
        in
          case tabOpt of
            SOME _ =>
              intNum prec (integrand, Finite RealBall.negOne, Finite RealBall.one, tabOpt)
          | NONE =>
              let
                val tol = Int.max (8, Int.- (prec, 8))
                val opts : BallCalc.quad_opts = {
                  relTolBits = tol,
                  absTolBits = tol,
                  maxEvals = 16384,
                  maxDepth = 16
                }
                val cert = BallCalc.integrateComplex prec opts (integrand, ComplexBall.fromRealBall RealBall.negOne,
                                                             ComplexBall.fromRealBall RealBall.one)
              in
                if ComplexBall.isFinite cert then
                  {value = cert, rigor = MathError.Certified}
                else
                  intNum prec (integrand, Finite RealBall.negOne, Finite RealBall.one, NONE)
              end
        end
    end

  (* ---- Romberg quadrature ---- *)

  fun intNumRomb (prec : int) (f : int -> RealBall.t -> RealBall.t,
                             a : RealBall.t, b : RealBall.t) : RealBall.t approx =
    let
      val () = checkPrec ("intNumRomb", prec)
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) then
        MathError.raiseError (MathError.Domain, "intNumRomb", "endpoints must be finite")
      else if RealBall.eq (a, b) = RealBall.SurelyTrue then
        {value = RealBall.zero, rigor = MathError.Heuristic}
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
          val swapped = RealBall.gt (a, b) = RealBall.SurelyTrue
          val (a0, b0) = if swapped then (b, a) else (a, b)
          val len = RealBall.sub wp (b0, a0)
          val t0 = RealBall.mul2Exp (RealBall.mul wp (len, RealBall.add wp (f wp a0, f wp b0)), IntInf.fromInt ~1)
          val maxJ = 20
          val tol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 4))))
          fun refineStep (j, it, prevRow) =
            if Int.> (j, maxJ) then List.last prevRow
            else
              let
                val del = RealBall.divide wp (len, RealBall.fromInt it)
                fun sumMid (k, acc) =
                  if Int.>= (k, it) then acc
                  else
                    let
                      val halfIdx = RealBall.add wp (RealBall.fromInt k, halfBall)
                      val x = RealBall.add wp (a0, RealBall.mul wp (halfIdx, del))
                    in
                      sumMid (Int.+ (k, 1), RealBall.add wp (acc, f wp x))
                    end
                val midSum = sumMid (0, RealBall.zero)
                val tJ = RealBall.mul2Exp (RealBall.add wp (List.hd prevRow, RealBall.mul wp (del, midSum)), IntInf.fromInt ~1)
                fun buildRow (m, pow4, cur, prevList, acc) =
                  case prevList of
                    [] => List.rev (cur :: acc)
                  | p :: ps =>
                      let
                        val nextPow4 = RealBall.mul2Exp (pow4, z2)
                        val rNext = RealBall.divide wp (RealBall.sub wp (RealBall.mul wp (nextPow4, cur), p),
                                                      RealBall.sub wp (nextPow4, RealBall.one))
                      in
                        buildRow (Int.+ (m, 1), nextPow4, rNext, ps, cur :: acc)
                      end
                val row = buildRow (1, RealBall.one, tJ, prevRow, [])
                val best = List.last row
                val prevBest = List.last prevRow
                val diff = realMagUpper (RealBall.sub wp (best, prevBest))
                val scale = Mag.max (Mag.one, realMagUpper best)
              in
                if Int.>= (j, 4) andalso Mag.compare (diff, Mag.mul (tol, scale)) <> GREATER then
                  best
                else
                  refineStep (Int.+ (j, 1), Int.* (2, it), row)
              end
          val res0 = refineStep (1, 1, [t0])
          val signed = if swapped then RealBall.neg res0 else res0
        in
          {value = RealBall.add prec (signed, RealBall.zero), rigor = MathError.Heuristic}
        end
    end

  (* ---- IntFuncInit ---- *)

  fun intFuncInit (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                                a : endpoint, b : endpoint, tabOpt : intnum_tab option) : intfunc_tab =
    let
      val () = checkPrec ("intFuncInit", prec)
      val () = validateEndpoint ("intFuncInit", a)
      val () = validateEndpoint ("intFuncInit", b)
      val tab = case tabOpt of SOME t => t | NONE => intNumInit prec (a, b, NONE)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
    in
      case #plan tab of
        PlanFinite {a = fa, b = fb, tab = dt} =>
          let
            val mid = RealBall.mul2Exp (RealBall.add wp (fa, fb), IntInf.fromInt ~1)
            val half = RealBall.mul2Exp (RealBall.sub wp (fb, fa), IntInf.fromInt ~1)
            val ds = #xp dt
            val ws = #wp dt
            val n = Vector.length ds
            val xps = Vector.tabulate (n, fn k => RealBall.sub wp (fb, RealBall.mul wp (half, Vector.sub (ds, k))))
            val xms = Vector.tabulate (n, fn k => RealBall.add wp (fa, RealBall.mul wp (half, Vector.sub (ds, k))))
            val w0f = ComplexBall.scale wp (RealBall.mul wp (half, #w0 dt), f wp (ComplexBall.fromRealBall mid))
            val wpf = Vector.tabulate (n, fn k =>
                        ComplexBall.scale wp (RealBall.mul wp (half, Vector.sub (ws, k)),
                                              f wp (ComplexBall.fromRealBall (Vector.sub (xps, k)))))
            val wmf = Vector.tabulate (n, fn k =>
                        ComplexBall.scale wp (RealBall.mul wp (half, Vector.sub (ws, k)),
                                              f wp (ComplexBall.fromRealBall (Vector.sub (xms, k)))))
          in
            {prec = prec, aSpec = a, bSpec = b, h = #h dt, x0 = mid, w0f = w0f,
             xp = xps, wpf = wpf, xm = xms, wmf = wmf}
          end
      | _ =>
          let
            fun extractTable (PlanSemiInf {tab = dt, ...}) = SOME dt
              | extractTable (PlanFullInf {tab = dt, ...}) = SOME dt
              | extractTable _ = NONE
            val dt = case extractTable (#plan tab) of
                       SOME d => d
                     | NONE => initExpSinhTable (wp, 0)
            val n = Vector.length (#xp dt)
            val xps = #xp dt
            val wps = #wp dt
            val xms = if Vector.length (#xm dt) = n then #xm dt
                      else Vector.tabulate (n, fn k => RealBall.neg (Vector.sub (xps, k)))
            val wms = if Vector.length (#wm dt) = n then #wm dt else wps
            val w0f = ComplexBall.scale wp (#w0 dt, f wp (ComplexBall.fromRealBall (#x0 dt)))
            val wpf = Vector.tabulate (n, fn k =>
                        ComplexBall.scale wp (Vector.sub (wps, k), f wp (ComplexBall.fromRealBall (Vector.sub (xps, k)))))
            val wmf = Vector.tabulate (n, fn k =>
                        ComplexBall.scale wp (Vector.sub (wms, k), f wp (ComplexBall.fromRealBall (Vector.sub (xms, k)))))
          in
            {prec = prec, aSpec = a, bSpec = b, h = #h dt, x0 = #x0 dt, w0f = w0f,
             xp = xps, wpf = wpf, xm = xms, wmf = wmf}
          end
    end

  (* ---- CVZ Chebyshev acceleration (sumAlt) and van Wijngaarden condensation (sumPos) ---- *)

  fun sumAlt (prec : int) (f : int -> IntInf.int -> ComplexBall.t, start : IntInf.int) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumAlt", prec)
      (* nTerms >= ceil(0.39322 * (prec + 7)) + 2 *)
      val nTerms = Int.max (8, Int.+ (Real.ceil (0.39322 * Real.fromInt (Int.+ (prec, 7))), 2))
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Int.quot (Int.* (13, nTerms), 5), 48)))
      (* Exact Chebyshev integer d_N = T_N(3) via d_0 = 1, d_1 = 3, d_k = 6*d_{k-1} - d_{k-2} *)
      fun cheb3 (k, dPrev, dCur) =
        if Int.>= (k, nTerms) then dCur
        else cheb3 (Int.+ (k, 1), dCur, IntInf.- (IntInf.* (z6, dCur), dPrev))
      val dInt = if nTerms = 0 then z1 else if nTerms = 1 then z3 else cheb3 (1, z1, z3)
      fun loop (k, idx, az, c, acc) =
        if Int.>= (k, nTerms) then acc
        else
          let
            val cNext = IntInf.+ (az, c)
            val term = ComplexBall.scale wp (RealBall.fromIntInf cNext, f wp idx)
            val nextAcc = ComplexBall.add wp (acc, term)
          in
            if k = Int.- (nTerms, 1) then nextAcc
            else
              let
                val num = IntInf.* (IntInf.* (IntInf.fromInt (Int.* (2, Int.- (nTerms, k))),
                                              IntInf.fromInt (Int.+ (nTerms, k))), az)
                val den = IntInf.* (IntInf.fromInt (Int.+ (k, 1)), IntInf.fromInt (Int.+ (Int.* (2, k), 1)))
                val azNext = IntInf.quot (num, den)
              in
                loop (Int.+ (k, 1), IntInf.+ (idx, z1), azNext, cNext, nextAcc)
              end
          end
      val rawSum = loop (0, start, IntInf.fromInt ~1, dInt, ComplexBall.zero)
      val res = ComplexBall.divide prec (rawSum, ComplexBall.fromIntInf dInt)
    in
      {value = res, rigor = MathError.Heuristic}
    end

  fun sumPos (prec : int) (f : int -> IntInf.int -> RealBall.t, start : IntInf.int) : RealBall.t approx =
    let
      val () = checkPrec ("sumPos", prec)
      val nBase = Int.max (8, Int.+ (Real.ceil (0.39322 * Real.fromInt (Int.+ (prec, 7))), 2))
      val nTerms = if Int.rem (nBase, 2) = 1 then Int.+ (nBase, 1) else nBase
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Int.quot (Int.* (13, nTerms), 5), 48)))
      val a0 = IntInf.- (start, z1)
      val sArr = Array.array (Int.+ (nTerms, 1), RealBall.zero)
      val gCut = Int.~ (Int.+ (wp, 8))
      fun binSum k =
        let
          fun findL (l, kl) =
            if Int.> (Int.* (2, kl), nTerms) then (l, kl)
            else findL (Int.+ (l, 1), Int.* (2, kl))
          val (l, kl) = findL (0, k)
          val gLim = Int.- (gCut, l)
          fun sumOuter (e, acc, zeroCount) =
            if Int.> (e, 2000) then acc
            else
              let
                val idx = IntInf.+ (a0, IntInf.<< (IntInf.fromInt kl, Word.fromInt e))
                val fv = f wp idx
                val scaled = RealBall.mul2Exp (fv, IntInf.fromInt e)
                val nextAcc = RealBall.add wp (acc, scaled)
                val sMag = realMagUpper scaled
                val isSmall =
                  Mag.isZero sMag orelse
                  (case Mag.toManExp sMag of
                     NONE => false
                   | SOME {exp, ...} => IntInf.compare (exp, IntInf.fromInt gLim) = LESS)
              in
                if isSmall then
                  if Int.>= (zeroCount, 2) then nextAcc
                  else sumOuter (Int.+ (e, 1), nextAcc, Int.+ (zeroCount, 1))
                else
                  sumOuter (Int.+ (e, 1), nextAcc, 0)
              end
          val tTop = sumOuter (0, RealBall.zero, 0)
          val () = Array.update (sArr, kl, tTop)
          fun fillDown (i, tCur) =
            if Int.< (i, 0) then ()
            else
              let
                val ki = Int.quot (kl, IntInf.toInt (IntInf.<< (z1, Word.fromInt (Int.- (l, i)))))
                val fv = f wp (IntInf.+ (a0, IntInf.fromInt ki))
                val tNext = RealBall.add wp (fv, RealBall.mul2Exp (tCur, z1))
              in
                Array.update (sArr, ki, tNext);
                fillDown (Int.- (i, 1), tNext)
              end
        in
          fillDown (Int.- (l, 1), tTop)
        end
      fun fillOdds k =
        if Int.> (k, nTerms) then ()
        else (binSum k; fillOdds (Int.+ (k, 2)))
      val () = fillOdds 1
      fun cheb3 (k, dPrev, dCur) =
        if Int.>= (k, nTerms) then dCur
        else cheb3 (Int.+ (k, 1), dCur, IntInf.- (IntInf.* (z6, dCur), dPrev))
      val dInt = cheb3 (1, z1, z3)
      fun altLoop (k, az, c, acc) =
        if Int.>= (k, nTerms) then acc
        else
          let
            val cNext = IntInf.+ (az, c)
            val sk = Array.sub (sArr, Int.+ (k, 1))
            val term = RealBall.mul wp (RealBall.fromIntInf cNext, sk)
            val nextAcc = if Int.rem (k, 2) = 0 then RealBall.add wp (acc, term)
                          else RealBall.sub wp (acc, term)
          in
            if k = Int.- (nTerms, 1) then nextAcc
            else
              let
                val num = IntInf.* (IntInf.* (IntInf.fromInt (Int.* (2, Int.- (nTerms, k))),
                                              IntInf.fromInt (Int.+ (nTerms, k))), az)
                val den = IntInf.* (IntInf.fromInt (Int.+ (k, 1)), IntInf.fromInt (Int.+ (Int.* (2, k), 1)))
              in
                altLoop (Int.+ (k, 1), IntInf.quot (num, den), cNext, nextAcc)
              end
          end
      val raw = altLoop (0, IntInf.fromInt ~1, dInt, RealBall.zero)
    in
      {value = RealBall.divide prec (raw, RealBall.fromIntInf dInt), rigor = MathError.Heuristic}
    end

  (* ---- Direct convergent sum & product (sumInf, prodInf, prodEuler) ---- *)

  fun sumInf (prec : int) (f : int -> IntInf.int -> ComplexBall.t, start : IntInf.int) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumInf", prec)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val tol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 6))))
      val maxTerms = 200000
      fun loop (k, idx, sum, streak) =
        if Int.>= (k, maxTerms) then
          MathError.raiseError (MathError.Budget, "sumInf", "series did not converge within term budget")
        else
          let
            val t = f wp idx
            val nextSum = ComplexBall.add wp (sum, t)
            val tMag = complexMagUpper t
            val sMag = Mag.max (Mag.one, complexMagUpper nextSum)
            val small = Mag.compare (tMag, Mag.mul (tol, sMag)) <> GREATER
            val nextStreak = if small then Int.+ (streak, 1) else 0
          in
            if Int.>= (nextStreak, 3) then nextSum
            else loop (Int.+ (k, 1), IntInf.+ (idx, z1), nextSum, nextStreak)
          end
      val res = loop (0, start, ComplexBall.zero, 0)
    in
      {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
    end

  fun prodInf (prec : int) (f : int -> IntInf.int -> ComplexBall.t, start : IntInf.int) : ComplexBall.t approx =
    let
      val () = checkPrec ("prodInf", prec)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val tol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, 6))))
      val maxTerms = 200000
      fun loop (k, idx, prod, streak) =
        if Int.>= (k, maxTerms) then
          MathError.raiseError (MathError.Budget, "prodInf", "infinite product did not converge within term budget")
        else
          let
            val fk = f wp idx
            val factor = ComplexBall.add wp (ComplexBall.one, fk)
          in
            if ComplexBall.isZero factor then ComplexBall.zero
            else
              let
                val nextProd = ComplexBall.mul wp (prod, factor)
                val small = Mag.compare (complexMagUpper fk, tol) <> GREATER
                val nextStreak = if small then Int.+ (streak, 1) else 0
              in
                if Int.>= (nextStreak, 3) then nextProd
                else loop (Int.+ (k, 1), IntInf.+ (idx, z1), nextProd, nextStreak)
              end
          end
      val res = loop (0, start, ComplexBall.one, 0)
    in
      {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
    end

  fun sievePrimesUpTo (nMax : int) : int list =
    if Int.< (nMax, 2) then []
    else
      let
        val arr = Array.array (Int.+ (nMax, 1), true)
        val () = Array.update (arr, 0, false)
        val () = Array.update (arr, 1, false)
        fun markFrom (p, j) =
          if Int.> (j, nMax) then ()
          else (Array.update (arr, j, false); markFrom (p, Int.+ (j, p)))
        fun outer p =
          if Int.> (Int.* (p, p), nMax) then ()
          else (if Array.sub (arr, p) then markFrom (p, Int.* (p, p)) else (); outer (Int.+ (p, 1)))
        val () = outer 2
        fun collect (p, acc) =
          if Int.< (p, 2) then acc
          else if Array.sub (arr, p) then collect (Int.- (p, 1), p :: acc)
          else collect (Int.- (p, 1), acc)
      in
        collect (nMax, [])
      end

  fun isSmallPrime (n : IntInf.int) : bool =
    if IntInf.< (n, z2) then false
    else if n = z2 orelse n = z3 then true
    else if IntInf.rem (n, z2) = z0 orelse IntInf.rem (n, z3) = z0 then false
    else
      let
        val five = IntInf.fromInt 5
        val six = IntInf.fromInt 6
        fun loop d =
          if IntInf.> (IntInf.* (d, d), n) then true
          else if IntInf.rem (n, d) = z0 orelse IntInf.rem (n, IntInf.+ (d, z2)) = z0 then false
          else loop (IntInf.+ (d, six))
      in
        loop five
      end

  fun prodEuler (prec : int) (f : int -> IntInf.int -> ComplexBall.t,
                              startPrime : IntInf.int, endPrime : IntInf.int) : ComplexBall.t =
    let
      val () = checkPrec ("prodEuler", prec)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
      val lo = if IntInf.< (startPrime, z2) then z2 else startPrime
    in
      if IntInf.> (lo, endPrime) then ComplexBall.one
      else if IntInf.> (IntInf.- (endPrime, lo), IntInf.fromInt 2000000) then
        MathError.raiseError (MathError.Budget, "prodEuler", "prime range exceeds budget")
      else if IntInf.<= (endPrime, IntInf.fromInt 200000) then
        let
          val ps = sievePrimesUpTo (IntInf.toInt endPrime)
          val loInt = IntInf.toInt lo
          val res = List.foldl (fn (p, acc) =>
                                  if Int.< (p, loInt) then acc
                                  else ComplexBall.mul wp (acc, f wp (IntInf.fromInt p)))
                               ComplexBall.one ps
        in
          ComplexBall.add prec (res, ComplexBall.zero)
        end
      else
        let
          fun loop (p, acc) =
            if IntInf.> (p, endPrime) then acc
            else if isSmallPrime p then loop (IntInf.+ (p, z1), ComplexBall.mul wp (acc, f wp p))
            else loop (IntInf.+ (p, z1), acc)
          val res = loop (lo, ComplexBall.one)
        in
          ComplexBall.add prec (res, ComplexBall.zero)
        end
    end

  (* ---- Oscillatory quadrature (intNumOsc) ---- *)

  fun brentRealRoot (wp : int, f : int -> RealBall.t -> RealBall.t,
                     a0 : RealBall.t, b0 : RealBall.t) : RealBall.t =
    let
      val midA = RealBall.fromBigFloat (RealBall.mid a0)
      val midB = RealBall.fromBigFloat (RealBall.mid b0)
      val fa = f wp midA
      val fb = f wp midB
    in
      if realBallIsZeroTol (wp, fa) then midA
      else if realBallIsZeroTol (wp, fb) then midB
      else
        let
          val tol = Mag.from2Exp (IntInf.fromInt (Int.~ wp))
          fun loop (iter, a, fa, b, fb, c, fc, d, e) =
            if Int.> (iter, Int.+ (Int.* (2, wp), 32)) then b
            else
              let
                val (c1, fc1, d1, e1) =
                  if (RealBall.isPositive fb andalso RealBall.isPositive fc) orelse
                     (RealBall.isNegative fb andalso RealBall.isNegative fc) then
                    (a, fa, RealBall.sub wp (b, a), RealBall.sub wp (b, a))
                  else (c, fc, d, e)
                val (a2, fa2, b2, fb2, c2, fc2) =
                  if Mag.compare (realMagUpper fc1, realMagUpper fb) = LESS then
                    (b, fb, c1, fc1, b, fb)
                  else (a, fa, b, fb, c1, fc1)
              in
                if realBallIsZeroTol (wp, fb2) then b2
                else
                  let
                    val m = RealBall.mul2Exp (RealBall.sub wp (c2, b2), IntInf.fromInt ~1)
                    val tol1 = Mag.mul (tol, Mag.max (Mag.one, realMagUpper b2))
                    val tol1Ball =
                      RealBall.fromBigFloat (BigFloat.mul (wp, BigFloat.ToPosInf,
                        BigFloat.from2Exp (IntInf.fromInt (Int.~ wp)),
                        BigFloat.max (BigFloat.one, BigFloat.abs (RealBall.mid b2))))
                  in
                    if Mag.compare (realMagUpper m, tol1) <> GREATER then b2
                    else
                      let
                        val (d2, e2) =
                          if Mag.compare (realMagUpper e1, tol1) <> LESS andalso
                             Mag.compare (realMagUpper fa2, realMagUpper fb2) = GREATER then
                            let
                              val s = RealBall.divide wp (fb2, fa2)
                              val (p0, q0) =
                                if RealBall.eq (a2, c2) = RealBall.SurelyTrue then
                                  (RealBall.mul2Exp (RealBall.mul wp (m, s), z1), RealBall.sub wp (RealBall.one, s))
                                else
                                  let
                                    val qRat = RealBall.divide wp (fa2, fc2)
                                    val r = RealBall.divide wp (fb2, fc2)
                                    val r1 = RealBall.sub wp (r, RealBall.one)
                                    val pTmp = RealBall.mul wp (s, RealBall.sub wp (
                                                 RealBall.mul2Exp (RealBall.mul wp (RealBall.mul wp (m, qRat), RealBall.sub wp (qRat, r)), z1),
                                                 RealBall.mul wp (RealBall.sub wp (b2, a2), r1)))
                                    val qTmp = RealBall.mul wp (RealBall.mul wp (RealBall.sub wp (qRat, RealBall.one), r1),
                                                                RealBall.sub wp (s, RealBall.one))
                                  in
                                    (pTmp, qTmp)
                                  end
                              (* Normalize sign so p >= 0 while preserving step = -p0 / q0 = p / q *)
                              val (p, q) =
                                if RealBall.isPositive p0 then (p0, RealBall.neg q0)
                                else (RealBall.neg p0, q0)
                              val min1 = RealBall.sub wp (RealBall.mul wp (RealBall.fromInt 3, RealBall.mul wp (m, q)),
                                           RealBall.abs (RealBall.mul wp (tol1Ball, q)))
                              val min2 = RealBall.abs (RealBall.mul wp (e1, q))
                            in
                              if RealBall.isFinite p andalso RealBall.isFinite q andalso RealBall.isNonzero q andalso
                                 RealBall.lt (RealBall.mul2Exp (p, z1), RealBall.min wp (min1, min2)) = RealBall.SurelyTrue then
                                (RealBall.divide wp (p, q), d1)
                              else (m, m)
                            end
                          else (m, m)
                        val a3 = b2
                        val fa3 = fb2
                        val b3 =
                          if Mag.compare (realMagUpper d2, tol1) = GREATER then
                            RealBall.fromBigFloat (RealBall.mid (RealBall.add wp (b2, d2)))
                          else if RealBall.isPositive m then
                            RealBall.fromBigFloat (RealBall.mid (RealBall.add wp (b2, tol1Ball)))
                          else
                            RealBall.fromBigFloat (RealBall.mid (RealBall.sub wp (b2, tol1Ball)))
                        val fb3 = f wp b3
                      in
                        loop (Int.+ (iter, 1), a3, fa3, b3, fb3, c2, fc2, d2, e2)
                      end
                  end
              end
          val (lo, hi) = if RealBall.gt (midA, midB) = RealBall.SurelyTrue then (midB, midA) else (midA, midB)
          val fLo = if RealBall.gt (midA, midB) = RealBall.SurelyTrue then fb else fa
          val fHi = if RealBall.gt (midA, midB) = RealBall.SurelyTrue then fa else fb
        in
          loop (0, lo, fLo, hi, fHi, lo, fLo, RealBall.sub wp (hi, lo), RealBall.sub wp (hi, lo))
        end
    end

  fun realGaussQuad (wp : int, nw : (RealBall.t * RealBall.t) vector,
                     f : int -> RealBall.t -> RealBall.t,
                     a : RealBall.t, b : RealBall.t) : RealBall.t =
    let
      val c = RealBall.mul2Exp (RealBall.add wp (a, b), IntInf.fromInt ~1)
      val h = RealBall.mul2Exp (RealBall.sub wp (b, a), IntInf.fromInt ~1)
      val n = Vector.length nw
      fun loop (j, acc) =
        if Int.>= (j, n) then acc
        else
          let
            val (xj, wj) = Vector.sub (nw, j)
            val x = RealBall.add wp (c, RealBall.mul wp (h, xj))
            val term = RealBall.mul wp (wj, f wp x)
          in
            loop (Int.+ (j, 1), RealBall.add wp (acc, term))
          end
    in
      RealBall.mul wp (h, loop (0, RealBall.zero))
    end

  fun intNumOsc (prec : int) (f : int -> RealBall.t -> RealBall.t,
                            a : RealBall.t,
                            phaseFunc : int -> RealBall.t -> RealBall.t) : RealBall.t approx =
    let
      val () = checkPrec ("intNumOsc", prec)
    in
      if not (RealBall.isFinite a) then
        MathError.raiseError (MathError.Domain, "intNumOsc", "lower endpoint must be finite")
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 64))
          val piR = RealConst.pi wp
          val phA = phaseFunc wp a
          val phA1 = phaseFunc wp (RealBall.add wp (a, RealBall.one))
          val diff1 = RealBall.sub wp (phA1, phA)
          val isConstPhase = realBallIsZeroTol (Int.quot (wp, 2), diff1)
          val increasing = RealBall.isNonNegative diff1
          fun nextPhaseZero (xCur : RealBall.t) : RealBall.t =
            if isConstPhase then RealBall.add wp (xCur, piR)
            else
              let
                val ph0 = phaseFunc wp xCur
                val target = if increasing then RealBall.add wp (ph0, piR)
                             else RealBall.sub wp (ph0, piR)
                fun g p x = RealBall.sub p (phaseFunc p x, target)
                val g0 = g wp xCur
                fun bracket (step, tries) =
                  if Int.> (tries, 60) then RealBall.add wp (xCur, piR)
                  else
                    let
                      val xTry = RealBall.add wp (xCur, step)
                      val gTry = g wp xTry
                    in
                      if (RealBall.isPositive g0 andalso RealBall.isNegative gTry) orelse
                         (RealBall.isNegative g0 andalso RealBall.isPositive gTry) orelse
                         realBallIsZeroTol (wp, gTry) then
                        brentRealRoot (wp, g, xCur, xTry)
                      else
                        bracket (RealBall.mul2Exp (step, z1), Int.+ (tries, 1))
                    end
              in
                bracket (RealBall.one, 0)
              end
          val x1 = nextPhaseZero a
          (* Align to first interior zero of f in (a, x1) if one exists *)
          val (headVal, startZero) =
            let
              val nScan = 16
              val step = RealBall.divide wp (RealBall.sub wp (x1, a), RealBall.fromInt nScan)
              val fa = f wp a
              fun scan (k, prevX, prevF) =
                if Int.> (k, nScan) then NONE
                else
                  let
                    val curX = RealBall.add wp (a, RealBall.mul wp (RealBall.fromInt k, step))
                    val curF = f wp curX
                  in
                    if (RealBall.isPositive prevF andalso RealBall.isNegative curF) orelse
                       (RealBall.isNegative prevF andalso RealBall.isPositive curF) then
                      SOME (brentRealRoot (wp, f, prevX, curX))
                    else
                      scan (Int.+ (k, 1), curX, curF)
                  end
            in
              if realBallIsZeroTol (Int.quot (wp, 2), fa) then (RealBall.zero, a)
              else
                case scan (1, a, fa) of
                  NONE => (RealBall.zero, a)
                | SOME z1 =>
                    if RealBall.eq (z1, x1) = RealBall.SurelyTrue then (RealBall.zero, a)
                    else
                      let
                        val opts : BallCalc.quad_opts = {
                          relTolBits = Int.max (12, Int.- (wp, 16)),
                          absTolBits = Int.max (12, Int.- (wp, 16)),
                          maxEvals = 8192,
                          maxDepth = 10
                        }
                      in
                        (BallCalc.integrateRealTanhSinh wp opts (f, a, z1), z1)
                      end
            end
          val nGl = Int.max (24, Int.quot (Int.+ (prec, 3), 2))
          val glNw = BallQuadInternal.getGaussLegendre (wp, nGl)
          val nCVZ = Int.max (8, Int.+ (Real.ceil (0.39322 * Real.fromInt (Int.+ (prec, 7))), 2))
          val wpAlt = Int.min (BigFloat.maxPrecBits, Int.+ (wp, Int.quot (Int.* (13, nCVZ), 5)))
          val zArr = Array.array (Int.+ (nCVZ, 1), startZero)
          fun fillZeros (k, curZ) =
            if Int.>= (k, nCVZ) then ()
            else
              let
                val nz = nextPhaseZero curZ
              in
                Array.update (zArr, Int.+ (k, 1), nz);
                fillZeros (Int.+ (k, 1), nz)
              end
          val () = fillZeros (0, startZero)
          fun pieceTerm p kInf =
            let
              val k = IntInf.toInt kInf
              val za = Array.sub (zArr, k)
              val zb = Array.sub (zArr, Int.+ (k, 1))
            in
              if k = 0 andalso RealBall.eq (headVal, RealBall.zero) = RealBall.SurelyTrue then
                let
                  val opts : BallCalc.quad_opts = {
                    relTolBits = Int.max (12, Int.- (p, 16)),
                    absTolBits = Int.max (12, Int.- (p, 16)),
                    maxEvals = 8192,
                    maxDepth = 10
                  }
                in
                  BallCalc.integrateRealTanhSinh p opts (f, za, zb)
                end
              else
                realGaussQuad (p, glNw, f, za, zb)
            end
          fun cheb3 (k, dPrev, dCur) =
            if Int.>= (k, nCVZ) then dCur
            else cheb3 (Int.+ (k, 1), dCur, IntInf.- (IntInf.* (z6, dCur), dPrev))
          val dInt = cheb3 (1, z1, z3)
          fun cvzLoop (k, az, c, acc) =
            if Int.>= (k, nCVZ) then acc
            else
              let
                val cNext = IntInf.+ (az, c)
                val uk = pieceTerm wpAlt (IntInf.fromInt k)
                val nextAcc = RealBall.add wpAlt (acc, RealBall.mul wpAlt (RealBall.fromIntInf cNext, uk))
              in
                if k = Int.- (nCVZ, 1) then nextAcc
                else
                  let
                    val num = IntInf.* (IntInf.* (IntInf.fromInt (Int.* (2, Int.- (nCVZ, k))),
                                                  IntInf.fromInt (Int.+ (nCVZ, k))), az)
                    val den = IntInf.* (IntInf.fromInt (Int.+ (k, 1)), IntInf.fromInt (Int.+ (Int.* (2, k), 1)))
                  in
                    cvzLoop (Int.+ (k, 1), IntInf.quot (num, den), cNext, nextAcc)
                  end
              end
          val tailSum = RealBall.divide wp (cvzLoop (0, IntInf.fromInt ~1, dInt, RealBall.zero),
                                         RealBall.fromIntInf dInt)
          val total = RealBall.add prec (headVal, tailSum)
        in
          {value = total, rigor = MathError.Heuristic}
        end
    end

  (* ---- Shifted Euler-Maclaurin (sumNumInit / sumNum) ---- *)

  fun asympToEndpoint (oper : string, asympOpt : RealBall.t option) : endpoint =
    case asympOpt of
      NONE => PosInf
    | SOME alpha =>
        if not (RealBall.isFinite alpha) then
          MathError.raiseError (MathError.Domain, oper, "asymptotic parameter must be finite")
        else if RealBall.isPositive alpha then
          ExpDecay {sign = 1, rate = alpha}
        else if RealBall.isZero alpha orelse
                RealBall.le (alpha, RealBall.fromInt ~2) = RealBall.SurelyTrue then
          PosInf
        else if RealBall.lt (alpha, RealBall.negOne) = RealBall.SurelyTrue then
          (* Slowly decreasing x^alpha, -2 < alpha < -1: use PosInf expsinh with large m *)
          PosInf
        else
          MathError.raiseError (MathError.Domain, oper, "series diverges for this asymptotic behavior")

  fun sumNumInit (prec : int) (asympOpt : RealBall.t option) : sumnum_tab =
    let
      val () = checkPrec ("sumNumInit", prec)
      val tailEp = asympToEndpoint ("sumNumInit", asympOpt)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 64))
      val d = RealBall.fromRational wp (Rational.make (z1, z4))
      val w0 = RealBall.toReal (SpecialBall.lambertWReal 64 (0, RealBall.fromInt 4))
      val nCut = Int.max (8, Real.ceil (0.6931471805599453 * Real.fromInt prec / (w0 * (1.0 + w0))) + 5)
      val k0 = Real.ceil (Real.fromInt nCut * w0)
      val k = if Int.rem (k0, 2) = 1 then Int.- (k0, 1) else k0
      val k2 = Int.max (2, Int.quot (k, 2))
      val kUse = Int.* (2, k2)
      val len = Int.+ (kUse, 2)
      (* s(x) = 1/(exp(4*asinh(x)) - 1) - 1/(4*asinh(x))
         Compute asinh(x) = integral_0^x (1 + t^2)^(-1/2) dt *)
      val onePlusX2 = BallSeries.realFromList [RealBall.one, RealBall.zero, RealBall.one]
      val invSqrt = BallSeries.realInv wp (len, BallSeries.realSqrt wp (len, onePlusX2))
      val asinhSer = BallSeries.realIntegral wp invSqrt
      val fourAsinh = BallSeries.realScale wp (RealBall.fromInt 4, asinhSer)
      (* 4*asinh(x) = 4x + c_3 x^3 + ... so divide out x before inverting! *)
      val sh1List = List.tabulate (Int.- (len, 1), fn j => BallSeries.realCoeff (fourAsinh, Int.+ (j, 1)))
      val sh1Ser = BallSeries.realFromList sh1List
      val expM1 = BallSeries.realSub wp (BallSeries.realExp wp (len, fourAsinh), BallSeries.realConst RealBall.one)
      val expM1DivX = BallSeries.realFromList (List.tabulate (Int.- (len, 1), fn j => BallSeries.realCoeff (expM1, Int.+ (j, 1))))
      (* s(x) * x = 1/(expM1DivX) - 1/(sh1Ser), so coeff_{2j-1}(s) = coeff_{2j}(s*x) *)
      val sxSer = BallSeries.realSub wp (BallSeries.realInv wp (Int.- (len, 1), expM1DivX),
                                        BallSeries.realInv wp (Int.- (len, 1), sh1Ser))
      (* Pascal triangle row binomial(2j - 1, j - m) *)
      fun binom (n, r) =
        if Int.< (r, 0) orelse Int.> (r, n) then z0
        else
          let
            val rUse = Int.min (r, Int.- (n, r))
            fun loop (i, num, den) =
              if Int.> (i, rUse) then IntInf.quot (num, den)
              else loop (Int.+ (i, 1),
                         IntInf.* (num, IntInf.fromInt (Int.- (n, Int.- (i, 1)))),
                         IntInf.* (den, IntInf.fromInt i))
          in
            loop (1, z1, z1)
          end
      val weights =
        Vector.tabulate (k2, fn mIdx =>
          let
            val m = Int.+ (mIdx, 1)
            fun sumJ (j, acc) =
              if Int.> (j, k2) then acc
              else
                let
                  val sCoeff = BallSeries.realCoeff (sxSer, Int.* (2, j))
                  val bCoeff = RealBall.fromIntInf (binom (Int.- (Int.* (2, j), 1), Int.- (j, m)))
                  val term = RealBall.mul2Exp (RealBall.mul wp (sCoeff, bCoeff), IntInf.fromInt (Int.- (1, Int.* (2, j))))
                in
                  sumJ (Int.+ (j, 1),
                        if Int.rem (j, 2) = 1 then RealBall.sub wp (acc, term)
                        else RealBall.add wp (acc, term))
                end
            val sm = sumJ (m, RealBall.zero)
          in
            if Int.rem (m, 2) = 1 then RealBall.neg sm else sm
          end)
      val intWp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val intTab = intNumInit intWp (Finite RealBall.zero, tailEp, NONE)
    in
      {prec = prec,
       kind = SumEulerMaclaurin {d = d, nCut = nCut, weights = weights, asymp = asympOpt, intTab = intTab}}
    end

  fun sumNum (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                           start : IntInf.int, tabOpt : sumnum_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumNum", prec)
      val tab = case tabOpt of
                  SOME t => t
                | NONE => sumNumInit prec NONE
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
    in
      case #kind tab of
        SumEulerMaclaurin {d, nCut, weights, asymp, intTab} =>
          let
            val nUse = IntInf.+ (start, IntInf.fromInt nCut)
            val nUseBall = RealBall.fromIntInf nUse
            val nUseCB = ComplexBall.fromRealBall nUseBall
            fun directLoop (idx, acc) =
              if IntInf.>= (idx, nUse) then acc
              else directLoop (IntInf.+ (idx, z1), ComplexBall.add wp (acc, f wp (ComplexBall.fromIntInf idx)))
            val sDirect = directLoop (start, ComplexBall.mul2Exp (f wp nUseCB, IntInf.fromInt ~1))
            val k2 = Vector.length weights
            fun corrLoop (mIdx, acc) =
              if Int.>= (mIdx, k2) then acc
              else
                let
                  val m = Int.+ (mIdx, 1)
                  val t = RealBall.mul wp (RealBall.fromInt (Int.- (Int.* (2, m), 1)), d)
                  val fMinus = f wp (ComplexBall.fromRealBall (RealBall.sub wp (nUseBall, t)))
                  val fPlus = f wp (ComplexBall.fromRealBall (RealBall.add wp (nUseBall, t)))
                  val term = ComplexBall.scale wp (Vector.sub (weights, mIdx), ComplexBall.sub wp (fMinus, fPlus))
                in
                  corrLoop (Int.+ (mIdx, 1), ComplexBall.add wp (acc, term))
                end
            val sCorr = corrLoop (0, sDirect)
            val tailEp = asympToEndpoint ("sumNum", asymp)
            fun fShifted p u = f p (ComplexBall.add p (nUseCB, u))
            val {value = intVal, ...} = intNum wp (fShifted, Finite RealBall.zero, tailEp, SOME intTab)
          in
            {value = ComplexBall.add prec (sCorr, intVal), rigor = MathError.Heuristic}
          end
      | _ => MathError.raiseError (MathError.Domain, "sumNum", "incompatible sumnum_tab")
    end

  (* ---- Abel-Plana summation (sumNumApInit / sumNumAp) ---- *)

  (* Symmetric tridiagonal Jacobi eigenvalues + Pade weights via QD on Stieltjes moments *)
  fun stieltjesGaussInit (wp : int, moments : RealBall.t vector, nNodes : int) : RealBall.t vector * RealBall.t vector =
    let
      fun midBall x = RealBall.fromBigFloat (RealBall.mid x)
      (* QD algorithm on M_0, M_1, ..., M_{2*nNodes - 1} -> c_1, c_2, ..., c_{2*nNodes} *)
      val lim = Int.- (Int.* (2, nNodes), 1)
      val qArr = Array.tabulate (lim, fn k => midBall (RealBall.divide wp (Vector.sub (moments, Int.+ (k, 1)),
                                                                            Vector.sub (moments, k))))
      val eArr = Array.array (Int.+ (lim, 1), RealBall.zero)
      val cArr = Array.array (Int.+ (lim, 2), RealBall.zero)
      val () = Array.update (cArr, 1, midBall (Vector.sub (moments, 0)))
      fun qdOuter j =
        if Int.> (j, nNodes) then ()
        else
          let
            val l = Int.- (lim, Int.* (2, j))
            val () = Array.update (cArr, Int.* (2, j), RealBall.neg (Array.sub (qArr, 0)))
          in
            if Int.< (j, nNodes) then
              let
                fun updE k =
                  if Int.> (k, l) then ()
                  else (Array.update (eArr, k, midBall (RealBall.sub wp (RealBall.add wp (Array.sub (eArr, Int.+ (k, 1)),
                                                                                       Array.sub (qArr, Int.+ (k, 1))),
                                                                        Array.sub (qArr, k))));
                        updE (Int.+ (k, 1)))
                val () = updE 0
                fun updQ k =
                  if Int.>= (k, l) then ()
                  else (Array.update (qArr, k, midBall (RealBall.divide wp (RealBall.mul wp (Array.sub (qArr, Int.+ (k, 1)),
                                                                                            Array.sub (eArr, Int.+ (k, 1))),
                                                                           Array.sub (eArr, k))));
                        updQ (Int.+ (k, 1)))
                val () = updQ 0
                val () = Array.update (cArr, Int.+ (Int.* (2, j), 1), RealBall.neg (Array.sub (eArr, 0)))
              in
                qdOuter (Int.+ (j, 1))
              end
            else ()
          end
      val () = qdOuter 1
      (* Build symmetric tridiagonal matrix J from Stieltjes coeffs tilde_c_k = -c_k > 0:
         alpha_0 = tilde_c_2, alpha_k = tilde_c_{2k+1} + tilde_c_{2k+2}, beta_k = tilde_c_{2k} * tilde_c_{2k+1} *)
      val diagBalls = Vector.tabulate (nNodes, fn r =>
        if r = 0 then RealBall.neg (Array.sub (cArr, 2))
        else RealBall.neg (RealBall.add wp (Array.sub (cArr, Int.+ (Int.* (2, r), 1)),
                                            Array.sub (cArr, Int.+ (Int.* (2, r), 2)))))
      val offBalls = Vector.tabulate (Int.max (0, Int.- (nNodes, 1)), fn i =>
        let
          val k = Int.+ (i, 1)
          val b = RealBall.mul wp (Array.sub (cArr, Int.* (2, k)),
                                   Array.sub (cArr, Int.+ (Int.* (2, k), 1)))
        in
          RealBall.sqrt wp b
        end)
      (* Fast O(n^2) implicit symmetric tridiagonal QR with Wilkinson shift in BigFloat *)
      fun symTridiagQr (qrWp : int) : BigFloat.t list option =
        if Int.<= (nNodes, 0) then SOME []
        else if nNodes = 1 then
          let
            val d0 = RealBall.mid (Vector.sub (diagBalls, 0))
          in
            if BigFloat.isFinite d0 then SOME [d0] else NONE
          end
        else
          let
            val mode = BigFloat.ToNearestEven
            fun bfAdd (x, y) = BigFloat.add (qrWp, mode, x, y)
            fun bfSub (x, y) = BigFloat.sub (qrWp, mode, x, y)
            fun bfMul (x, y) = BigFloat.mul (qrWp, mode, x, y)
            fun bfDiv (x, y) = BigFloat.divide (qrWp, mode, x, y)
            fun bfSqr x = BigFloat.sqr (qrWp, mode, x)
            fun bfHypot (x, y) = BigFloat.sqrt (qrWp, mode, bfAdd (bfSqr x, bfSqr y))
            val dQr = Array.tabulate (nNodes, fn i => BigFloat.round (qrWp, mode, RealBall.mid (Vector.sub (diagBalls, i))))
            val eQr = Array.tabulate (nNodes, fn i =>
              if Int.< (i, Int.- (nNodes, 1)) then
                BigFloat.round (qrWp, mode, RealBall.mid (Vector.sub (offBalls, i)))
              else BigFloat.zero)
            val allFiniteIn =
              Vector.foldl (fn (x, ok) => ok andalso BigFloat.isFinite (RealBall.mid x)) true diagBalls andalso
              Vector.foldl (fn (x, ok) => ok andalso BigFloat.isFinite (RealBall.mid x)) true offBalls
            val epsExp = IntInf.fromInt (Int.~ (Int.max (8, Int.- (qrWp, 4))))
            fun canDeflate m =
              let
                val em = Array.sub (eQr, m)
              in
                if BigFloat.isZero em then true
                else
                  let
                    val scale = bfAdd (BigFloat.abs (Array.sub (dQr, m)),
                                       BigFloat.abs (Array.sub (dQr, Int.+ (m, 1))))
                    val thresh = BigFloat.mul2Exp (scale, epsExp)
                  in
                    BigFloat.le (BigFloat.abs em, thresh)
                  end
              end
            fun findM m =
              if Int.>= (m, Int.- (nNodes, 1)) then m
              else if canDeflate m then (Array.update (eQr, m, BigFloat.zero); m)
              else findM (Int.+ (m, 1))
            fun chase (l, m, k, x, z) =
              if Int.>= (k, m) then true
              else
                let
                  val rr = bfHypot (x, z)
                in
                  if not (BigFloat.isFinite rr) then false
                  else
                    let
                      val (c, s) =
                        if BigFloat.isZero rr then (BigFloat.one, BigFloat.zero)
                        else (bfDiv (x, rr), bfDiv (z, rr))
                      val () = if Int.> (k, l) then Array.update (eQr, Int.- (k, 1), rr) else ()
                      val a = Array.sub (dQr, k)
                      val b = Array.sub (dQr, Int.+ (k, 1))
                      val ek = Array.sub (eQr, k)
                      val cc = bfSqr c
                      val ss = bfSqr s
                      val cs = bfMul (c, s)
                      val twoCsEk = BigFloat.mul2Exp (bfMul (cs, ek), z1)
                      val dkNew = bfAdd (bfAdd (bfMul (cc, a), twoCsEk), bfMul (ss, b))
                      val dk1New = bfAdd (bfSub (bfMul (ss, a), twoCsEk), bfMul (cc, b))
                      val ekNew = bfAdd (bfMul (cs, bfSub (b, a)), bfMul (bfSub (cc, ss), ek))
                      val () = Array.update (dQr, k, dkNew)
                      val () = Array.update (dQr, Int.+ (k, 1), dk1New)
                      val () = Array.update (eQr, k, ekNew)
                    in
                      if Int.< (k, Int.- (m, 1)) then
                        let
                          val ek1 = Array.sub (eQr, Int.+ (k, 1))
                          val zNext = bfMul (s, ek1)
                          val () = Array.update (eQr, Int.+ (k, 1), bfMul (c, ek1))
                        in
                          chase (l, m, Int.+ (k, 1), ekNew, zNext)
                        end
                      else true
                    end
                end
            fun iterL (l, iter) =
              if Int.>= (l, nNodes) then true
              else
                let
                  val m = findM l
                in
                  if m = l then iterL (Int.+ (l, 1), 0)
                  else if Int.>= (iter, 80) then false
                  else
                    let
                      val dm1 = Array.sub (dQr, Int.- (m, 1))
                      val dm = Array.sub (dQr, m)
                      val em1 = Array.sub (eQr, Int.- (m, 1))
                      val delta = BigFloat.mul2Exp (bfSub (dm1, dm), IntInf.fromInt ~1)
                      val r = bfHypot (delta, em1)
                      val mu =
                        if BigFloat.isZero r then dm
                        else
                          let
                            val denom =
                              if BigFloat.lt (delta, BigFloat.zero) then bfSub (delta, r)
                              else bfAdd (delta, r)
                          in
                            bfSub (dm, bfDiv (bfSqr em1, denom))
                          end
                      val x0 = bfSub (Array.sub (dQr, l), mu)
                      val z0Val = Array.sub (eQr, l)
                    in
                      if BigFloat.isFinite mu andalso chase (l, m, l, x0, z0Val) then
                        iterL (l, Int.+ (iter, 1))
                      else false
                    end
                end
          in
            if not allFiniteIn then NONE
            else if iterL (0, 0) then
              let
                val raw = Array.foldr op:: [] dQr
              in
                if List.all BigFloat.isFinite raw then SOME (ListSort.sort BigFloat.compare raw)
                else NONE
              end
            else NONE
          end
      fun fallbackEvals () : RealBall.t list =
        let
          val jRows = List.tabulate (nNodes, fn r =>
            List.tabulate (nNodes, fn col =>
              if r = col then Vector.sub (diagBalls, r)
              else if Int.abs (Int.- (r, col)) = 1 then Vector.sub (offBalls, Int.min (r, col))
              else RealBall.zero))
        in
          BallLinAlg.realEigenvaluesSym wp (BallLinAlg.realFromLists jRows)
        end
      (* Build denominator polynomial Q(x) and numerator P(x) for S(x) = P(x)/Q(x) = c_1 / (1 + c_2 x / ...) *)
      val cLen = Int.* (2, nNodes)
      fun polyAdd (a, b) = BallSeries.realAdd wp (a, b)
      fun polyShift1 p = BallSeries.realFromList (RealBall.zero :: BallSeries.realToList p)
      fun buildPQ (i, pCur, qCur) =
        if Int.< (i, 2) then
          (BallSeries.realScale wp (Array.sub (cArr, 1), qCur), polyAdd (pCur, qCur))
        else
          let
            val ci = Array.sub (cArr, i)
            val r = BallSeries.realScale wp (ci, polyShift1 qCur)
            val nextQ = polyAdd (pCur, qCur)
          in
            buildPQ (Int.- (i, 1), r, nextQ)
          end
      val (pSer, qSer) = buildPQ (cLen, BallSeries.realZero, BallSeries.realConst RealBall.one)
      (* E(u) = u^{qDeg} Q(1/u), N(u) = u^{qDeg - 1} P(1/u) -> w_j = N(u_j) / E'(u_j) *)
      val qDeg = Int.- (BallSeries.realLength qSer, 1)
      val eList = List.tabulate (Int.+ (qDeg, 1), fn k => BallSeries.realCoeff (qSer, Int.- (qDeg, k)))
      val eSer = BallSeries.realFromList eList
      val eDeriv = BallSeries.realDeriv wp eSer
      val nList = List.tabulate (qDeg, fn k => BallSeries.realCoeff (pSer, Int.- (Int.- (qDeg, 1), k)))
      val nSer = BallSeries.realFromList nList
      val stepTolExp = IntInf.fromInt (Int.~ (Int.max (8, Int.- (wp, 24))))
      val baseRad = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.max (8, Int.- (wp, 16)))))
      fun polishRootOpt (u0 : RealBall.t) : RealBall.t option =
        let
          fun step (k, u, prevStepMag) =
            if Int.>= (k, 8) then u
            else
              let
                val (eu, deu) = BallSeries.realEvalDeriv wp (eSer, u)
                val delta = RealBall.divide wp (eu, deu)
                val deltaMag = realMagUpper delta
                val uNext = RealBall.fromBigFloat (RealBall.mid (RealBall.sub wp (u, delta)))
              in
                if not (RealBall.isFinite uNext) then u
                else
                  let
                    val uScale = Mag.max (Mag.one, realMagUpper uNext)
                    val tol = Mag.mul2Exp (uScale, stepTolExp)
                  in
                    if Mag.compare (deltaMag, tol) <> GREATER then uNext
                    else if Int.>= (k, 2) andalso Mag.compare (Mag.mul2Exp (deltaMag, z1), prevStepMag) <> LESS then
                      uNext
                    else
                      step (Int.+ (k, 1), uNext, deltaMag)
                  end
              end
          val uMid = step (0, RealBall.fromBigFloat (RealBall.mid u0), Mag.posInf)
          val (em, deMid) = BallSeries.realEvalDeriv wp (eSer, uMid)
          val estErr = realMagUpper (RealBall.divide wp (em, deMid))
          val initRad =
            if Mag.isFinite estErr then Mag.max (baseRad, Mag.mul2Exp (estErr, z2))
            else baseRad
          fun certify (tries, rad) =
            let
              val (_, de) = BallSeries.realEvalDeriv wp (eSer, RealBall.addError (uMid, rad))
              val err = realMagUpper (RealBall.divide wp (em, de))
            in
              if Mag.isFinite err andalso Mag.compare (err, rad) <> GREATER then
                SOME (RealBall.addError (uMid, err))
              else if Int.>= (tries, 6) then NONE
              else
                let
                  val nextRad = if Mag.isFinite err then Mag.mul2Exp (err, z1)
                                else Mag.mul2Exp (rad, IntInf.fromInt 8)
                in
                  certify (Int.+ (tries, 1), nextRad)
                end
            end
        in
          if RealBall.isFinite uMid then certify (0, initRad) else NONE
        end
      fun allDisjoint [] = true
        | allDisjoint [_] = true
        | allDisjoint (a :: (rest as b :: _)) =
            not (RealBall.overlaps (a, b)) andalso allDisjoint rest
      val qrWp = Int.min (wp, Int.max (128, Int.+ (Int.quot (wp, 3), 64)))
      val fastPolishedOpt : RealBall.t list option =
        case symTridiagQr qrWp of
          NONE => NONE
        | SOME evBfs =>
            let
              fun collect ([], acc) =
                    let
                      val rs = List.rev acc
                    in
                      if allDisjoint rs then SOME rs else NONE
                    end
                | collect (ev :: rest, acc) =
                    (case polishRootOpt (RealBall.fromBigFloat ev) of
                       SOME r => collect (rest, r :: acc)
                     | NONE => NONE)
            in
              collect (evBfs, [])
            end
      val polishedList =
        case fastPolishedOpt of
          SOME rs => rs
        | NONE =>
            List.map (fn u0 =>
              case polishRootOpt u0 of
                SOME r => r
              | NONE => u0) (fallbackEvals ())
      val polishedNodes = Vector.fromList polishedList
      val weights = Vector.map (fn u =>
        let
          val nu = BallSeries.realEval wp (nSer, u)
          val deu = BallSeries.realEval wp (eDeriv, u)
        in
          RealBall.divide wp (nu, deu)
        end) polishedNodes
    in
      (polishedNodes, weights)
    end

  fun sumNumApInit (prec : int) (asympOpt : RealBall.t option) : sumnum_tab =
    let
      val () = checkPrec ("sumNumApInit", prec)
      val tailEp = asympToEndpoint ("sumNumApInit", asympOpt)
      val n0 = Real.ceil (Real.fromInt prec * 0.226)
      val n = Int.max (5, if Int.rem (n0, 2) = 0 then Int.+ (n0, 1) else n0)
      val nNodes = Int.quot (Int.+ (n, 1), 2)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Real.ceil (1.6 * Real.fromInt prec), 48))
      val moments = Vector.tabulate (Int.* (2, nNodes), fn j =>
        let
          val k = Int.+ (j, 1)
          val b2k = SpecialBall.bernoulliRat (Int.* (2, k))
          val absB = Rational.abs b2k
          val mk = Rational./ (absB, Rational.fromInt (Int.* (2, k)))
        in
          RealBall.fromRational wp mk
        end)
      val (uNodes, uWeights) = stieltjesGaussInit (wp, moments, nNodes)
      val intWp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
      val nodes = Vector.map (fn u => RealBall.sqrt intWp u) uNodes
      val weights = Vector.map (fn w => RealBall.mul2Exp (RealBall.add intWp (w, RealBall.zero), IntInf.fromInt ~1)) uWeights
      val intTab = intNumInit intWp (Finite RealBall.zero, tailEp, NONE)
    in
      {prec = prec,
       kind = SumAbelPlana {nodes = nodes, weights = weights, asymp = asympOpt, intTab = intTab}}
    end

  fun sumNumAp (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                             start : IntInf.int, tabOpt : sumnum_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumNumAp", prec)
      val tab = case tabOpt of
                  SOME t => t
                | NONE => sumNumApInit prec NONE
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
    in
      case #kind tab of
        SumAbelPlana {nodes, weights, asymp, intTab} =>
          let
            val nShift = Int.max (4, Real.ceil (Real.fromInt prec * 0.327))
            val nCutInf = IntInf.+ (start, IntInf.fromInt nShift)
            val nBall = RealBall.fromIntInf nCutInf
            val nCB = ComplexBall.fromRealBall nBall
            fun directLoop (idx, acc) =
              if IntInf.>= (idx, nCutInf) then acc
              else directLoop (IntInf.+ (idx, z1), ComplexBall.add wp (acc, f wp (ComplexBall.fromIntInf idx)))
            val sDirect = directLoop (start, ComplexBall.mul2Exp (f wp nCB, IntInf.fromInt ~1))
            val nG = Vector.length nodes
            fun gauExpLoop (j, acc) =
              if Int.>= (j, nG) then acc
              else
                let
                  val aj = Vector.sub (nodes, j)
                  val wj = Vector.sub (weights, j)
                  val fp = f wp (ComplexBall.rect (nBall, aj))
                  val fm = f wp (ComplexBall.rect (nBall, RealBall.neg aj))
                  val diffI = ComplexBall.mulI (ComplexBall.sub wp (fp, fm))
                  val term = ComplexBall.scale wp (RealBall.divide wp (wj, aj), diffI)
                in
                  gauExpLoop (Int.+ (j, 1), ComplexBall.add wp (acc, term))
                end
            val sAp = gauExpLoop (0, sDirect)
            val tailEp = asympToEndpoint ("sumNumAp", asymp)
            fun fShifted p u = f p (ComplexBall.add p (nCB, u))
            val {value = intVal, ...} = intNum wp (fShifted, Finite RealBall.zero, tailEp, SOME intTab)
          in
            {value = ComplexBall.add prec (sAp, intVal), rigor = MathError.Heuristic}
          end
      | _ => MathError.raiseError (MathError.Domain, "sumNumAp", "incompatible sumnum_tab")
    end

  (* ---- Lagrange extrapolation summation (sumNumLagrangeInit / sumNumLagrange) ---- *)

  fun sumNumLagrangeInit (prec : int) (asympOpt : RealBall.t option) : sumnum_tab =
    let
      val () = checkPrec ("sumNumLagrangeInit", prec)
      val alpha = case asympOpt of
                    NONE => RealBall.one
                  | SOME a =>
                      if not (RealBall.isFinite a) orelse not (RealBall.isPositive a) then
                        MathError.raiseError (MathError.Domain, "sumNumLagrangeInit", "alpha must be positive")
                      else a
      val isAlpha1 = RealBall.eq (alpha, RealBall.one) = RealBall.SurelyTrue
      val isAlpha2 = RealBall.eq (alpha, twoBall) = RealBall.SurelyTrue
      val (n, wp, weights) =
        if isAlpha1 then
          let
            val n0 = Real.ceil (0.332 * Real.fromInt prec)
            val nOdd = Int.max (5, if Int.rem (n0, 2) = 0 then Int.+ (n0, 1) else n0)
            val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Real.ceil (1.8444 * Real.fromInt nOdd), 32)))
            val nFact = factIntInf nOdd
            val wArr = Array.array (nOdd, RealBall.zero)
            val bArr = Array.array (Int.+ (nOdd, 1), z1)
            fun fillBinom (k, bCur) =
              if Int.> (k, nOdd) then ()
              else
                let
                  val bNext = IntInf.quot (IntInf.* (bCur, IntInf.fromInt (Int.- (Int.+ (nOdd, 1), k))), IntInf.fromInt k)
                in
                  Array.update (bArr, k, bNext);
                  fillBinom (Int.+ (k, 1), bNext)
                end
            val () = fillBinom (1, z1)
            fun fillW (k, suffix) =
              if Int.< (k, 1) then ()
              else
                let
                  val termInt = IntInf.* (Array.sub (bArr, k), IntInf.pow (IntInf.fromInt k, nOdd))
                  val signedInt = if Int.rem (k, 2) = 0 then IntInf.~ termInt else termInt
                  val nextSuffix = IntInf.+ (suffix, signedInt)
                in
                  Array.update (wArr, Int.- (k, 1), RealBall.fromRational wp2 (Rational.make (nextSuffix, nFact)));
                  fillW (Int.- (k, 1), nextSuffix)
                end
            val () = fillW (nOdd, z0)
          in
            (nOdd, wp2, Array.vector wArr)
          end
        else if isAlpha2 then
          let
            val n0 = Real.ceil (0.228 * Real.fromInt prec)
            val nOdd = Int.max (5, if Int.rem (n0, 2) = 0 then Int.+ (n0, 1) else n0)
            val twoN = Int.* (2, nOdd)
            val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Real.ceil (1.18696 * Real.fromInt nOdd), 32)))
            val twoNFact = factIntInf twoN
            val wArr = Array.array (nOdd, RealBall.zero)
            val bArr = Array.array (Int.+ (twoN, 1), z1)
            fun fillBinom (k, bCur) =
              if Int.> (k, twoN) then ()
              else
                let
                  val bNext = IntInf.quot (IntInf.* (bCur, IntInf.fromInt (Int.- (Int.+ (twoN, 1), k))), IntInf.fromInt k)
                in
                  Array.update (bArr, k, bNext);
                  fillBinom (Int.+ (k, 1), bNext)
                end
            val () = fillBinom (1, z1)
            fun fillW (k, told, cum) =
              if Int.< (k, 1) then ()
              else
                let
                  val tnew0 = IntInf.* (Array.sub (bArr, Int.- (nOdd, k)), IntInf.pow (IntInf.fromInt k, twoN))
                  val tnew = if Int.rem (k, 2) = 0 then IntInf.~ tnew0 else tnew0
                  val nextTold = IntInf.+ (told, tnew)
                  val nextCum = IntInf.+ (cum, nextTold)
                in
                  Array.update (wArr, Int.- (k, 1), RealBall.fromRational wp2 (Rational.make (nextCum, twoNFact)));
                  fillW (Int.- (k, 1), tnew, nextCum)
                end
            val top = IntInf.pow (IntInf.fromInt nOdd, twoN)
            val () = Array.update (wArr, Int.- (nOdd, 1), RealBall.fromRational wp2 (Rational.make (top, twoNFact)))
            val () = fillW (Int.- (nOdd, 1), top, top)
          in
            (nOdd, wp2, Array.vector wArr)
          end
        else
          let
            val aR = realApprox64 alpha
            val c1 = if aR >= 2.0 then 0.228
                     else if aR >= 1.0 then 0.332
                     else if aR >= 0.5 then 0.62
                     else if aR >= 0.333 then 1.18
                     else 2.5
            val c2 = if aR >= 2.0 then 1.19
                     else if aR >= 1.0 then 1.85
                     else if aR >= 0.5 then 2.65
                     else if aR >= 0.333 then 3.16
                     else 3.55
            val n0 = Real.ceil (c1 * Real.fromInt prec)
            val nOdd = Int.max (5, if Int.rem (n0, 2) = 0 then Int.+ (n0, 1) else n0)
            val wp2 = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Real.ceil (c2 * Real.fromInt nOdd), 32)))
            val us = Vector.tabulate (nOdd, fn k =>
                       RealElem.pow wp2 (RealBall.fromInt (Int.+ (k, 1)), alpha))
            val rawW = Vector.tabulate (nOdd, fn i =>
              let
                val ui = Vector.sub (us, i)
                fun prodJ (j, acc) =
                  if Int.>= (j, nOdd) then acc
                  else if j = i then prodJ (Int.+ (j, 1), acc)
                  else prodJ (Int.+ (j, 1), RealBall.mul wp2 (acc, RealBall.sub wp2 (ui, Vector.sub (us, j))))
                val denom = prodJ (0, RealBall.one)
              in
                RealBall.divide wp2 (RealBall.powInt wp2 (ui, IntInf.fromInt (Int.- (nOdd, 1))), denom)
              end)
            val wArr = Array.array (nOdd, RealBall.zero)
            fun fillSuf (k, acc) =
              if Int.< (k, 0) then ()
              else
                let
                  val s = RealBall.add wp2 (acc, Vector.sub (rawW, k))
                in
                  Array.update (wArr, k, s);
                  fillSuf (Int.- (k, 1), s)
                end
            val () = fillSuf (Int.- (nOdd, 1), RealBall.zero)
          in
            (nOdd, wp2, Array.vector wArr)
          end
      val _ = n
    in
      {prec = prec,
       kind = SumLagrange {alpha = alpha, workPrec = wp, weights = weights, isAlpha2 = isAlpha2}}
    end

  fun sumNumLagrange (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                                   start : IntInf.int, tabOpt : sumnum_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumNumLagrange", prec)
      val tab = case tabOpt of SOME t => t | NONE => sumNumLagrangeInit prec NONE
    in
      case #kind tab of
        SumLagrange {workPrec, weights, isAlpha2, ...} =>
          let
            val n = Vector.length weights
            val wp = Int.max (workPrec, Int.+ (prec, 32))
            val (baseSum, effStart) =
              if isAlpha2 then
                if IntInf.> (IntInf.abs (IntInf.- (start, z1)), IntInf.fromInt 100000) then
                  MathError.raiseError (MathError.Budget, "sumNumLagrange", "start offset exceeds budget for alpha=2")
                else if IntInf.> (start, z1) then
                  let
                    fun loop (k, acc) =
                      if IntInf.>= (k, start) then acc
                      else loop (IntInf.+ (k, z1), ComplexBall.add wp (acc, f wp (ComplexBall.fromIntInf k)))
                  in
                    (ComplexBall.neg (loop (z1, ComplexBall.zero)), z1)
                  end
                else
                  let
                    fun loop (k, acc) =
                      if IntInf.> (k, z0) then acc
                      else loop (IntInf.+ (k, z1), ComplexBall.add wp (acc, f wp (ComplexBall.fromIntInf k)))
                  in
                    (loop (start, ComplexBall.zero), z1)
                  end
              else (ComplexBall.zero, start)
            fun sumLoop (k, acc) =
              if Int.>= (k, n) then acc
              else
                let
                  val idx = IntInf.+ (effStart, IntInf.fromInt k)
                  val term = ComplexBall.scale wp (Vector.sub (weights, k), f wp (ComplexBall.fromIntInf idx))
                in
                  sumLoop (Int.+ (k, 1), ComplexBall.add wp (acc, term))
                end
            val res = sumLoop (0, baseSum)
          in
            {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
          end
      | _ => MathError.raiseError (MathError.Domain, "sumNumLagrange", "incompatible sumnum_tab")
    end

  (* ---- Monien Gaussian summation (sumNumMonienInit / sumNumMonien) ---- *)

  fun sumNumMonienInit (prec : int) (asympOpt : RealBall.t option) : sumnum_tab =
    let
      val () = checkPrec ("sumNumMonienInit", prec)
      val b = case asympOpt of
                NONE => RealBall.one
              | SOME bv =>
                  if not (RealBall.isFinite bv) orelse not (RealBall.isPositive bv) then
                    MathError.raiseError (MathError.Domain, "sumNumMonienInit", "asymptotic parameter b must satisfy 1 + b > 1 (b > 0)")
                  else bv
      val ga = RealBall.add 64 (RealBall.one, b)
      val gaR = Real.max (1.01, realApprox64 ga)
      val bit = 2.0 * Real.fromInt prec / gaR
      val d = bit * 0.6931471805599453
      val n = Int.max (4, Real.ceil (d / Real.max (0.5, Math.ln (Real.max (2.0, d)) - 1.0)))
      val wp = Int.min (BigFloat.maxPrecBits,
                        Int.max (Real.ceil (2.05 * bit),
                                 Int.+ (Int.* (8, n), 128)) + 48)
      val bWp = RealBall.add wp (b, RealBall.zero)
      val moments = Vector.tabulate (Int.* (2, n), fn j =>
                      SpecialBall.zetaReal wp (RealBall.add wp (RealBall.fromInt (Int.+ (j, 1)), bWp)))
      (* Moments M_j = zeta(j + 1 + b) = sum_{k>=1} 1/k^(j + 1 + b).
         The Stieltjes measure has support in (0, 1] for u = 1/k!
         Check: sum M_j z^j = sum_{k>=1} 1/(k^(b+1) (1 - z/k)) -> poles at z = k >= 1, i.e. u = 1/k in (0, 1]! *)
      val (uNodes, uWeights) = stieltjesGaussInit (wp, moments, n)
      (* u_j = 1/r_j -> r_j = 1/u_j >= 1, weight w_j = res_u * r_j^b *)
      val nodes = Vector.map (fn u => RealBall.inv prec u) uNodes
      val weights = Vector.tabulate (n, fn j =>
        let
          val u = Vector.sub (uNodes, j)
          val r = RealBall.inv wp u
          val wu = Vector.sub (uWeights, j)
          (* Residue relation: P_tilde(z)/Q_tilde(z) at z = 1/u = r has w_r = wu * r^(b + 1) *)
          val rb1 = RealElem.pow wp (r, RealBall.add wp (bWp, RealBall.one))
        in
          RealBall.mul prec (wu, rb1)
        end)
    in
      {prec = prec,
       kind = SumMonien {workPrec = wp, nodes = nodes, weights = weights}}
    end

  fun sumNumMonien (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                                 start : IntInf.int, tabOpt : sumnum_tab option) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumNumMonien", prec)
      val tab = case tabOpt of SOME t => t | NONE => sumNumMonienInit prec NONE
    in
      case #kind tab of
        SumMonien {workPrec, nodes, weights} =>
          let
            val wp = Int.max (workPrec, Int.+ (prec, 32))
            val shift = RealBall.fromIntInf (IntInf.- (start, z1))
            val n = Vector.length nodes
            fun loop (j, acc) =
              if Int.>= (j, n) then acc
              else
                let
                  val xj = RealBall.add wp (Vector.sub (nodes, j), shift)
                  val wj = Vector.sub (weights, j)
                  val term = ComplexBall.scale wp (wj, f wp (ComplexBall.fromRealBall xj))
                in
                  loop (Int.+ (j, 1), ComplexBall.add wp (acc, term))
                end
            val res = loop (0, ComplexBall.zero)
          in
            {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
          end
      | _ => MathError.raiseError (MathError.Domain, "sumNumMonien", "incompatible sumnum_tab")
    end

  (* ---- Sidi's d-transformation (sumNumSidi) ---- *)

  fun sumNumSidi (prec : int) (f : int -> IntInf.int -> ComplexBall.t, start : IntInf.int) : ComplexBall.t approx =
    let
      val () = checkPrec ("sumNumSidi", prec)
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Real.ceil (1.56 * Real.fromInt prec), 48))
      val maxN = Int.min (2048, Int.max (64, Int.* (4, prec)))
      val tol = Mag.from2Exp (IntInf.fromInt (Int.~ prec))
      val mArr = Array.array (Int.+ (maxN, 2), ComplexBall.zero)
      val nArr = Array.array (Int.+ (maxN, 2), ComplexBall.zero)
      val s0 = f wp start
      fun loop (n, sum, tCur, wPrev, wBest, bestErr, failCount) =
        if Int.> (n, maxN) then wBest
        else
          let
            val nextSum = ComplexBall.add wp (sum, tCur)
            val tNext = f wp (IntInf.+ (start, IntInf.fromInt n))
            val c =
              if complexBallIsZeroTol (wp, tNext) then
                ComplexBall.fromRealBall (RealBall.divide wp (RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt prec)),
                                                             RealBall.fromInt n))
              else
                ComplexBall.inv wp (ComplexBall.scale wp (RealBall.fromInt n, tNext))
            val idx = Int.- (n, 1)
            val () = Array.update (mArr, idx, ComplexBall.mul wp (nextSum, c))
            val () = Array.update (nArr, idx, c)
          in
            if n = 1 then loop (2, nextSum, tNext, wPrev, wBest, bestErr, 0)
            else
              let
                fun inner s =
                  if Int.< (s, 0) then ()
                  else
                    let
                      val s1 = Int.+ (s, 1)
                      val dRat = Rational.make (IntInf.fromInt (Int.* (s1, n)), IntInf.fromInt (Int.- (n, s1)))
                      val dBall = ComplexBall.fromRational wp dRat
                    in
                      Array.update (mArr, s, ComplexBall.mul wp (dBall, ComplexBall.sub wp (Array.sub (mArr, s), Array.sub (mArr, s1))));
                      Array.update (nArr, s, ComplexBall.mul wp (dBall, ComplexBall.sub wp (Array.sub (nArr, s), Array.sub (nArr, s1))));
                      inner (Int.- (s, 1))
                    end
                val () = inner (Int.- (n, 2))
                val n0 = Array.sub (nArr, 0)
              in
                if ComplexBall.containsZero n0 then
                  if Int.>= (failCount, 12) then wBest
                  else loop (Int.+ (n, 1), nextSum, tNext, wPrev, wBest, bestErr, Int.+ (failCount, 1))
                else
                  let
                    val w = ComplexBall.divide wp (Array.sub (mArr, 0), n0)
                    val err = complexMagUpper (ComplexBall.sub wp (w, wPrev))
                    val scale = Mag.max (Mag.one, complexMagUpper w)
                  in
                    if Int.>= (n, 4) andalso Mag.compare (err, Mag.mul (tol, scale)) <> GREATER then w
                    else if Mag.compare (err, bestErr) = LESS then
                      loop (Int.+ (n, 1), nextSum, tNext, w, w, err, 0)
                    else if Int.>= (failCount, 12) then wBest
                    else loop (Int.+ (n, 1), nextSum, tNext, w, wBest, bestErr, Int.+ (failCount, 1))
                  end
              end
          end
      val res = loop (1, ComplexBall.zero, s0, ComplexBall.zero, ComplexBall.zero, Mag.posInf, 0)
    in
      {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
    end

  (* ---- Rational polynomial helpers for certified rational sums & products ---- *)

  fun trimRatVec (v : Rational.t vector) : Rational.t list =
    let
      fun dropZeros [] = []
        | dropZeros (c :: cs) = if Rational.isZero c then dropZeros cs else c :: cs
    in
      List.rev (dropZeros (List.rev (Vector.foldr op:: [] v)))
    end

  fun evalRatPoly (p : Rational.t list, x : Rational.t) : Rational.t =
    List.foldr (fn (c, acc) => Rational.+ (c, Rational.* (acc, x))) Rational.zero p

  fun evalRatPolyComplex (wp : int, p : Rational.t list, z : ComplexBall.t) : ComplexBall.t =
    List.foldr (fn (c, acc) => ComplexBall.add wp (ComplexBall.fromRational wp c, ComplexBall.mul wp (acc, z)))
               ComplexBall.zero p

  fun evalRatPolyReal (wp : int, p : Rational.t list, x : RealBall.t) : RealBall.t =
    List.foldr (fn (c, acc) => RealBall.add wp (RealBall.fromRational wp c, RealBall.mul wp (acc, x)))
               RealBall.zero p

  fun ratPolyDegree (p : Rational.t list) : int =
    Int.- (List.length p, 1)

  fun ratPolyDeriv (p : Rational.t list) : Rational.t list =
    case p of
      [] => []
    | _ :: rest =>
        let
          fun loop (_, []) = []
            | loop (k, c :: cs) = Rational.* (Rational.fromInt k, c) :: loop (Int.+ (k, 1), cs)
          fun trimRev [] = []
            | trimRev (c :: cs) = if Rational.isZero c then trimRev cs else c :: cs
        in
          List.rev (trimRev (List.rev (loop (1, rest))))
        end

  fun ratPolyMul (a : Rational.t list, b : Rational.t list) : Rational.t list =
    if List.null a orelse List.null b then []
    else
      let
        val la = List.length a
        val lb = List.length b
        val arr = Array.array (Int.- (Int.+ (la, lb), 1), Rational.zero)
        val aVec = Vector.fromList a
        val bVec = Vector.fromList b
        fun loopI i =
          if Int.>= (i, la) then ()
          else
            let
              val ai = Vector.sub (aVec, i)
              fun loopJ j =
                if Int.>= (j, lb) then ()
                else
                  let
                    val ij = Int.+ (i, j)
                  in
                    Array.update (arr, ij, Rational.+ (Array.sub (arr, ij), Rational.* (ai, Vector.sub (bVec, j))));
                    loopJ (Int.+ (j, 1))
                  end
            in
              if not (Rational.isZero ai) then loopJ 0 else ();
              loopI (Int.+ (i, 1))
            end
        val () = loopI 0
        fun trimRev [] = []
          | trimRev (c :: cs) = if Rational.isZero c then trimRev cs else c :: cs
      in
        List.rev (trimRev (List.rev (Array.foldr op:: [] arr)))
      end

  fun ratPolySub (a : Rational.t list, b : Rational.t list) : Rational.t list =
    let
      fun subL ([], []) = []
        | subL (x :: xs, []) = x :: subL (xs, [])
        | subL ([], y :: ys) = Rational.~ y :: subL ([], ys)
        | subL (x :: xs, y :: ys) = Rational.- (x, y) :: subL (xs, ys)
      fun trimRev [] = []
        | trimRev (c :: cs) = if Rational.isZero c then trimRev cs else c :: cs
    in
      List.rev (trimRev (List.rev (subL (a, b))))
    end

  fun ratPolyShift (p : Rational.t list, a : IntInf.int) : Rational.t list =
    if a = z0 then p
    else
      let
        val aRat = Rational.fromIntInf a
        val lin = [aRat, Rational.one]
      in
        List.foldr (fn (c, acc) =>
          let
            val prod = ratPolyMul (acc, lin)
          in
            case prod of
              [] => if Rational.isZero c then [] else [c]
            | h :: t => Rational.+ (c, h) :: t
          end) [] p
      end

  fun cauchyRootBound (q : Rational.t list) : RealBall.t =
    case List.rev q of
      [] => RealBall.one
    | qd :: rest =>
        let
          val qdAbs = Rational.abs qd
          val mx = List.foldl (fn (c, m) => Rational.max (m, Rational./ (Rational.abs c, qdAbs)))
                              Rational.zero rest
        in
          RealBall.fromRational 64 (Rational.+ (Rational.one, mx))
        end

  fun trimRatList (cs : Rational.t list) : Rational.t list =
    let
      fun trimRev [] = []
        | trimRev (x :: xs) = if Rational.isZero x then trimRev xs else x :: xs
    in
      List.rev (trimRev (List.rev cs))
    end

  fun magPowLower (base : Mag.t, e : int) : Mag.t =
    let
      fun loop (b, k, acc) =
        if Int.<= (k, 0) then acc
        else
          let
            val acc' = if Int.rem (k, 2) = 1 then Mag.mulLower (acc, b) else acc
            val k' = Int.quot (k, 2)
          in
            if k' = 0 then acc' else loop (Mag.mulLower (b, b), k', acc')
          end
    in
      loop (base, e, Mag.one)
    end

  (* Rigorous Cauchy envelope for |P(w)/Q(w)| * x^(dq - dp) on |w - x| = x/2 with x >= 4R:
     |P(w)| <= (sum |p_i|) (3/2)^dp x^dp, |Q(w)| >= |q_dq| (x/4)^dq -> const = (sum |p_i| / |q_dq|) * 3^dp * 2^(2*dq - dp). *)
  fun ratCauchyEnvelope (p : Rational.t list, q : Rational.t list) : Mag.t =
    let
      val pt = trimRatList p
      val qt = trimRatList q
    in
      if List.null pt orelse List.null qt then Mag.zero
      else
        let
          val dp = ratPolyDegree pt
          val dq = ratPolyDegree qt
          val sumP = List.foldl (fn (c, acc) => Rational.+ (acc, Rational.abs c)) Rational.zero pt
          val qLead = Rational.abs (List.last qt)
          val sumPMag = realMagUpper (RealBall.fromRational 64 sumP)
          val qLeadMag = realMagLower (RealBall.fromRational 64 qLead)
          val threePow = Mag.pow (Mag.fromInt 3, dp)
          val exp2 = Int.- (Int.* (2, dq), dp)
        in
          Mag.mul2Exp (Mag.divide (Mag.mul (sumPMag, threePow), qLeadMag), IntInf.fromInt exp2)
        end
    end

  (* Rigorous Cauchy envelope for sup_{|z| = r0} |P(z)/Q(z)| where r0 >= 2R >= 2:
     |P(z)| <= (sum |p_i|) r0^dp, |Q(z)| >= |q_dq| (r0 / 2)^dq -> 2^dq * (sum |p_i|) / (|q_dq| * r0^(dq - dp)). *)
  fun ratCauchyRecipEnvelope (p : Rational.t list, q : Rational.t list, r0MagLo : Mag.t) : Mag.t =
    let
      val pt = trimRatList p
      val qt = trimRatList q
    in
      if List.null pt orelse List.null qt then Mag.zero
      else
        let
          val dp = ratPolyDegree pt
          val dq = ratPolyDegree qt
          val vF = Int.max (0, Int.- (dq, dp))
          val sumP = List.foldl (fn (c, acc) => Rational.+ (acc, Rational.abs c)) Rational.zero pt
          val qLead = Rational.abs (List.last qt)
          val sumPMag = realMagUpper (RealBall.fromRational 64 sumP)
          val qLeadMag = realMagLower (RealBall.fromRational 64 qLead)
        in
          Mag.mul2Exp (Mag.divide (sumPMag, Mag.mulLower (qLeadMag, magPowLower (r0MagLo, vF))),
                       IntInf.fromInt dq)
        end
    end

  fun ceilBoundToInt (oper : string, x : RealBall.t, maxAllowed : int) : int =
    let
      val hi = RealBall.upper 64 x
    in
      if not (BigFloat.isFinite hi) then
        MathError.raiseError (MathError.Budget, oper, "root bound exceeds budget")
      else
        let
          val cInf = BigFloat.ceil hi
        in
          if IntInf.> (cInf, IntInf.fromInt maxAllowed) then
            MathError.raiseError (MathError.Budget, oper, "root bound exceeds budget")
          else if IntInf.< (cInf, z1) then 1
          else IntInf.toInt cInf
        end
    end

  fun bernoulliKEvenAndN (oper : string, prec : int, rBound : RealBall.t) : int * int * int =
    let
      val k0 = Int.max (50, Real.ceil (0.241 * Real.fromInt prec))
      val k = if Int.rem (k0, 2) = 1 then Int.+ (k0, 1) else k0
      val bk = SpecialBall.bernoulli 64 k
      val bkScaled = RealBall.mul2Exp (RealBall.abs bk, IntInf.fromInt (Int.+ (prec, Int.+ (k, 16))))
      val root = RealBall.rootN 64 (k, bkScaled)
      val rCeil = ceilBoundToInt (oper, rBound, 16384)
      val rootCeil = ceilBoundToInt (oper, root, 65536)
      val nMin = Int.max (Int.* (4, rCeil), Int.+ (Int.+ (rCeil, 1), rootCeil))
    in
      (k, rCeil, Int.max (8, nMin))
    end

  (* ---- Certified rational sums (sumNumRat) ---- *)

  fun sumNumRat (prec : int) (numCoeffs : Rational.t vector, denCoeffs : Rational.t vector,
                              start : IntInf.int) : ComplexBall.t =
    let
      val () = checkPrec ("sumNumRat", prec)
      val p = trimRatVec numCoeffs
      val q = trimRatVec denCoeffs
    in
      if List.null q then
        MathError.raiseError (MathError.DivByZero, "sumNumRat", "denominator polynomial is zero")
      else if List.null p then
        ComplexBall.zero
      else
        let
          val dp = ratPolyDegree p
          val dq = ratPolyDegree q
        in
          if Int.> (dp, Int.- (dq, 2)) then
            MathError.raiseError (MathError.Domain, "sumNumRat", "rational sum diverges (need deg(P) <= deg(Q) - 2)")
          else
            let
              val pShift = ratPolyShift (p, start)
              val qShift = ratPolyShift (q, start)
              val rBound = cauchyRootBound qShift
              val (kEven, rCeil, nRaw) = bernoulliKEvenAndN ("sumNumRat", prec, rBound)
              val nCut = Int.min (65536, Int.max (Int.* (4, rCeil), nRaw))
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Int.quot (kEven, 2), 64)))
              fun sumDirect (idx, acc) =
                if Int.>= (idx, nCut) then acc
                else
                  let
                    val x = Rational.fromInt idx
                    val qx = evalRatPoly (qShift, x)
                  in
                    if Rational.isZero qx then
                      MathError.raiseError (MathError.DivByZero, "sumNumRat", "pole at summation integer")
                    else
                      let
                        val px = evalRatPoly (pShift, x)
                        val term = RealBall.fromRational wp (Rational./ (px, qx))
                      in
                        sumDirect (Int.+ (idx, 1), RealBall.add wp (acc, term))
                      end
                  end
              val sDirect = sumDirect (0, RealBall.zero)
              val nBall = RealBall.fromInt nCut
              val pAtN = RealBall.fromRational wp (evalRatPoly (pShift, Rational.fromInt nCut))
              val qAtN = RealBall.fromRational wp (evalRatPoly (qShift, Rational.fromInt nCut))
              val fAtN = RealBall.divide wp (pAtN, qAtN)
              val sHalf = RealBall.add wp (sDirect, RealBall.mul2Exp (fAtN, IntInf.fromInt ~1))
              (* Taylor series of P(N + t) / Q(N + t) mod t^(kEven + 1) *)
              val pN = ratPolyShift (pShift, IntInf.fromInt nCut)
              val qN = ratPolyShift (qShift, IntInf.fromInt nCut)
              val serLen = Int.+ (kEven, 2)
              val pNSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) pN)
              val qNSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) qN)
              val fNSer = BallSeries.realDivide wp (serLen, pNSer, qNSer)
              fun emDerivLoop (j, acc) =
                if Int.> (j, kEven) then acc
                else
                  let
                    val bj = SpecialBall.bernoulli wp j
                    val cj1 = BallSeries.realCoeff (fNSer, Int.- (j, 1))
                    val t = RealBall.divide wp (RealBall.mul wp (bj, cj1), RealBall.fromInt j)
                  in
                    emDerivLoop (Int.+ (j, 2), RealBall.add wp (acc, t))
                  end
              val sEm = emDerivLoop (2, RealBall.zero)
              (* Integral int_N^oo P(x)/Q(x) dx via expansion in u = 1/x around u = 0:
                 P(1/u)/Q(1/u) = sum_{m >= 2} c_m u^m *)
              val nMagLo = Mag.fromIntInfLower (IntInf.fromInt nCut)
              val nMagUp = Mag.fromInt nCut
              val r0Int = Int.* (2, rCeil)
              val r0MagLo = Mag.fromIntInfLower (IntInf.fromInt r0Int)
              val r0MagUp = Mag.fromInt r0Int
              val ratioUp = Mag.divide (r0MagUp, nMagLo)
              val lLim = Int.max (32, Int.+ (Real.ceil (Real.fromInt (Int.+ (prec, 16)) /
                                                       Real.max (0.5, Real.~ (Math.ln (Mag.toReal ratioUp)) / 0.6931471805599453)), 8))
              val lLimSafe = Int.min (2048, lLim)
              val pRecip = List.rev (List.tabulate (Int.+ (dq, 1), fn i =>
                if Int.<= (i, dp) then List.nth (pShift, i) else Rational.zero))
              val qRecip = List.rev qShift
              val pRecipSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) pRecip)
              val qRecipSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) qRecip)
              val uLen = Int.+ (lLimSafe, 2)
              val fRecipSer = BallSeries.realDivide wp (uLen, pRecipSer, qRecipSer)
              val nInv = RealBall.inv wp nBall
              fun intLoop (m, uPow, acc) =
                if Int.> (m, lLimSafe) then acc
                else
                  let
                    val cm = BallSeries.realCoeff (fRecipSer, m)
                    val term = RealBall.divide wp (RealBall.mul wp (cm, uPow), RealBall.fromInt (Int.- (m, 1)))
                  in
                    intLoop (Int.+ (m, 1), RealBall.mul wp (uPow, nInv), RealBall.add wp (acc, term))
                  end
              val sInt0 = intLoop (2, nInv, RealBall.zero)
              (* Certified Cauchy envelope for integral tail + EM Bernoulli remainder (handles lacunary series) *)
              val m0Mag = ratCauchyRecipEnvelope (pShift, qShift, r0MagLo)
              val intTail = Mag.mul (Mag.divide (Mag.mul (m0Mag, nMagUp), Mag.fromIntInfLower (IntInf.fromInt lLimSafe)),
                                     Mag.divide (Mag.pow (ratioUp, Int.+ (lLimSafe, 1)),
                                                 Mag.subLower (Mag.one, ratioUp)))
              val emRem =
                let
                  val bkMag = realMagUpper (SpecialBall.bernoulli 64 kEven)
                  val vF = Int.- (dq, dp)
                  val cF = ratCauchyEnvelope (pShift, qShift)
                  val denomExp = Int.- (Int.+ (kEven, vF), 1)
                in
                  Mag.divide (Mag.mul2Exp (Mag.mul (bkMag, cF), IntInf.fromInt kEven),
                              Mag.mulLower (Mag.fromIntInfLower (IntInf.fromInt denomExp), magPowLower (nMagLo, denomExp)))
                end
              val sInt = RealBall.addError (sInt0, Mag.add (intTail, emRem))
              val total = RealBall.add prec (sInt, RealBall.sub wp (sHalf, sEm))
            in
              ComplexBall.fromRealBall total
            end
        end
    end

  (* ---- Certified rational prime sums & products (sumEulerRat, prodEulerRat) ---- *)

  fun mobiusVector (nMax : int) : int vector =
    let
      val mu = Array.array (Int.+ (nMax, 1), 1)
      val isComp = Array.array (Int.+ (nMax, 1), false)
      val () = Array.update (mu, 0, 0)
      fun outer p =
        if Int.> (p, nMax) then ()
        else
          (if not (Array.sub (isComp, p)) then
             let
               fun mark (j) =
                 if Int.> (j, nMax) then ()
                 else (Array.update (isComp, j, true);
                       Array.update (mu, j, Int.~ (Array.sub (mu, j)));
                       mark (Int.+ (j, p)))
               val p2 = Int.* (p, p)
               fun markSq j =
                 if Int.> (j, nMax) then ()
                 else (Array.update (mu, j, 0); markSq (Int.+ (j, p2)))
             in
               mark p;
               if Int.<= (p2, nMax) then markSq p2 else ()
             end
           else ();
           outer (Int.+ (p, 1)))
      val () = outer 2
    in
      Array.vector mu
    end

  fun logZetaMinusPrimes (wp : int, s : int, primes : int list) : RealBall.t =
    let
      val z = SpecialBall.zetaReal wp (RealBall.fromInt s)
      val sInf = IntInf.fromInt s
      fun mulPrimes ([], acc) = acc
        | mulPrimes (p :: ps, acc) =
            let
              val pPowInv = RealBall.inv wp (RealBall.powInt wp (RealBall.fromInt p, sInf))
              val fac = RealBall.sub wp (RealBall.one, pPowInv)
            in
              mulPrimes (ps, RealBall.mul wp (acc, fac))
            end
    in
      RealElem.ln wp (mulPrimes (primes, z))
    end

  fun sumLogZetaCoeffs (prec : int, ser : BallSeries.real_series, primes : int list,
                        nCut : int, vF : int, lim : int, r0Mag : Mag.t, m0Mag : Mag.t,
                        isProd : bool) : RealBall.t =
    let
      val mu = mobiusVector lim
      val log2N = Math.ln (Real.fromInt nCut) / 0.6931471805599453
      val baseScaleExp =
        if isProd then 0
        else Int.* (vF, Int.+ (Real.ceil log2N, 1))
      val log2P = Int.+ (IntInf.log2 (IntInf.fromInt (Int.max (2, List.length primes))), 1)
      val coeffPrec = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 64))
      val accPrec = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (baseScaleExp, 48)))
      val skipTol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.+ (prec, Int.+ (baseScaleExp, 24)))))
      val nCutLo = Mag.fromIntInfLower (IntInf.fromInt nCut)
      fun mobiusWeighted n =
        let
          fun loop (d, acc) =
            if Int.> (d, n) then acc
            else if Int.rem (n, d) = 0 then
              let
                val md = Vector.sub (mu, d)
              in
                if md = 0 then loop (Int.+ (d, 1), acc)
                else
                  let
                    val c = BallSeries.realCoeff (ser, Int.quot (n, d))
                    val t = RealBall.divide coeffPrec (RealBall.mul coeffPrec (RealBall.fromInt md, c),
                                                       RealBall.fromInt d)
                  in
                    loop (Int.+ (d, 1), RealBall.add coeffPrec (acc, t))
                  end
              end
            else loop (Int.+ (d, 1), acc)
        in
          loop (1, RealBall.zero)
        end
      fun sumLoop (n, acc) =
        if Int.> (n, lim) then acc
        else
          let
            val tn = mobiusWeighted n
            val tnMag = realMagUpper tn
          in
            if Mag.isZero tnMag then sumLoop (Int.+ (n, 1), acc)
            else
              let
                (* Rigorous bound: 0 <= ln(zeta_{>N}(n)) <= 1 / ((n - 1) * N^(n - 1)) for n >= 2, N >= 2 *)
                val lznDen = Mag.mulLower (Mag.fromIntInfLower (IntInf.fromInt (Int.- (n, 1))),
                                           magPowLower (nCutLo, Int.- (n, 1)))
                val lznBound = Mag.divide (Mag.one, lznDen)
                val termBound = Mag.mul (tnMag, lznBound)
              in
                if Mag.compare (termBound, skipTol) <> GREATER then
                  sumLoop (Int.+ (n, 1), RealBall.addError (acc, termBound))
                else
                  let
                    val tnExp =
                      case Mag.toManExp tnMag of
                        NONE => 0
                      | SOME {exp, ...} =>
                          if IntInf.<= (exp, z0) then 0
                          else if IntInf.> (exp, IntInf.fromInt BigFloat.maxPrecBits) then BigFloat.maxPrecBits
                          else IntInf.toInt exp
                    val wpN = Int.min (BigFloat.maxPrecBits,
                                       Int.+ (prec, Int.+ (baseScaleExp, Int.+ (tnExp, Int.+ (log2P, 48)))))
                    val lzn = logZetaMinusPrimes (wpN, n, primes)
                  in
                    sumLoop (Int.+ (n, 1), RealBall.add accPrec (acc, RealBall.mul wpN (tn, lzn)))
                  end
              end
          end
      val s0 = sumLoop (vF, RealBall.zero)
      (* Rigorous tail bound: |t_n| <= 2 * m0 * r0^n and |ln zeta_{>N}(n)| <= (2*N/(n-1)) * N^(-n),
         so sum_{n > lim} |t_n ln zeta_{>N}(n)| <= (4 * m0 * N / lim) * (r0 / N)^(lim + 1) / (1 - r0 / N). *)
      val ratio = Mag.divide (r0Mag, nCutLo)
      val tailNum = Mag.mul (Mag.mul (m0Mag, Mag.fromInt nCut), Mag.pow (ratio, Int.+ (lim, 1)))
      val tailDen = Mag.mulLower (Mag.fromIntInfLower (IntInf.fromInt lim), Mag.subLower (Mag.one, ratio))
      val tailErr = Mag.mul2Exp (Mag.divide (tailNum, tailDen), z2)
    in
      RealBall.addError (s0, tailErr)
    end

  fun sumEulerRat (prec : int) (numCoeffs : Rational.t vector, denCoeffs : Rational.t vector,
                                startPrime : IntInf.int) : RealBall.t =
    let
      val () = checkPrec ("sumEulerRat", prec)
      val p = trimRatVec numCoeffs
      val q = trimRatVec denCoeffs
    in
      if List.null q then
        MathError.raiseError (MathError.DivByZero, "sumEulerRat", "denominator polynomial is zero")
      else if List.null p then
        RealBall.zero
      else
        let
          val dp = ratPolyDegree p
          val dq = ratPolyDegree q
          val vF = Int.- (dq, dp)
        in
          if Int.< (vF, 2) then
            MathError.raiseError (MathError.Domain, "sumEulerRat", "prime sum diverges (need deg(Q) - deg(P) >= 2)")
          else if IntInf.> (startPrime, IntInf.fromInt 200000) then
            MathError.raiseError (MathError.Budget, "sumEulerRat", "startPrime exceeds sieve budget")
          else
            let
              val rBound = cauchyRootBound q
              val rInt = ceilBoundToInt ("sumEulerRat", rBound, 50000)
              val r0Int = Int.* (2, rInt)
              val r0MagLo = Mag.fromIntInfLower (IntInf.fromInt r0Int)
              val r0Mag = Mag.fromInt r0Int
              val startP = IntInf.toInt (if IntInf.< (startPrime, z2) then z2 else startPrime)
              val nCut = Int.max (startP, Int.max (30, Int.* (2, r0Int)))
              val () =
                if Int.> (nCut, 200000) then
                  MathError.raiseError (MathError.Budget, "sumEulerRat", "sieve cutoff exceeds budget")
                else ()
              val nCutSafe = nCut
              val primes = sievePrimesUpTo nCutSafe
              val log2N = Math.ln (Real.fromInt nCutSafe) / 0.6931471805599453
              val log2R = Math.ln (Real.max (1.0, Mag.toReal r0Mag)) / 0.6931471805599453
              val lim = Int.min (1024, Int.max (Int.+ (vF, 4),
                                  Int.+ (Real.ceil (Real.fromInt (Int.+ (prec, 16)) / Real.max (0.5, log2N - log2R)), 4)))
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 64))
              val pRecip = List.rev (List.tabulate (Int.+ (dq, 1), fn i =>
                if Int.<= (i, dp) then List.nth (p, i) else Rational.zero))
              val qRecip = List.rev q
              val pSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) pRecip)
              val qSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) qRecip)
              val ser = BallSeries.realDivide wp (Int.+ (lim, 2), pSer, qSer)
              val m0Mag = ratCauchyRecipEnvelope (p, q, r0MagLo)
              val tail = sumLogZetaCoeffs (prec, ser, primes, nCutSafe, vF, lim, r0Mag, m0Mag, false)
              val direct = List.foldl (fn (pr, acc) =>
                if Int.< (pr, startP) then acc
                else
                  let
                    val prRat = Rational.fromInt pr
                    val qv = evalRatPoly (q, prRat)
                  in
                    if Rational.isZero qv then
                      MathError.raiseError (MathError.DivByZero, "sumEulerRat", "pole at prime")
                    else
                      RealBall.add wp (acc, RealBall.fromRational wp (Rational./ (evalRatPoly (p, prRat), qv)))
                  end) RealBall.zero primes
            in
              RealBall.add prec (direct, tail)
            end
        end
    end

  fun prodEulerRat (prec : int) (numCoeffs : Rational.t vector, denCoeffs : Rational.t vector,
                                 startPrime : IntInf.int) : RealBall.t =
    let
      val () = checkPrec ("prodEulerRat", prec)
      val p = trimRatVec numCoeffs
      val q = trimRatVec denCoeffs
    in
      if List.null q then
        MathError.raiseError (MathError.DivByZero, "prodEulerRat", "denominator polynomial is zero")
      else if p = q then
        RealBall.one
      else
        let
          val dp = ratPolyDegree p
          val dq = ratPolyDegree q
          val diff = ratPolySub (p, q)
          val dDiff = if List.null diff then ~1000000 else ratPolyDegree diff
          val vF = Int.- (dq, dDiff)
        in
          if Int.<= (dq, 0) orelse Int.< (dp, 0) orelse Int.< (vF, 2) then
            MathError.raiseError (MathError.Domain, "prodEulerRat", "prime product diverges (need P(x)/Q(x) - 1 = O(x^-2))")
          else if IntInf.> (startPrime, IntInf.fromInt 200000) then
            MathError.raiseError (MathError.Budget, "prodEulerRat", "startPrime exceeds sieve budget")
          else
            let
              val rBound = cauchyRootBound q
              val rInt = ceilBoundToInt ("prodEulerRat", rBound, 50000)
              fun findSafeR0 rCur =
                let
                  val d0 = ratCauchyRecipEnvelope (diff, q, Mag.fromIntInfLower (IntInf.fromInt rCur))
                in
                  if Mag.compare (d0, Mag.fromReal 0.5) <> GREATER then (rCur, d0)
                  else if Int.>= (rCur, 100000) then
                    MathError.raiseError (MathError.Budget, "prodEulerRat", "logarithm convergence radius exceeds sieve budget")
                  else findSafeR0 (Int.* (2, rCur))
                end
              val (r0Int, d0Mag) = findSafeR0 (Int.max (2, Int.* (2, rInt)))
              val r0Mag = Mag.fromInt r0Int
              val m0Mag = Mag.mul2Exp (d0Mag, z1)
              val startP = IntInf.toInt (if IntInf.< (startPrime, z2) then z2 else startPrime)
              val nCut = Int.max (startP, Int.max (30, Int.* (2, r0Int)))
              val () =
                if Int.> (nCut, 200000) then
                  MathError.raiseError (MathError.Budget, "prodEulerRat", "sieve cutoff exceeds budget")
                else ()
              val nCutSafe = nCut
              val primes = sievePrimesUpTo nCutSafe
              val log2N = Math.ln (Real.fromInt nCutSafe) / 0.6931471805599453
              val log2R = Math.ln (Real.max (1.0, Mag.toReal r0Mag)) / 0.6931471805599453
              val lim = Int.min (1024, Int.max (Int.+ (vF, 4),
                                  Int.+ (Real.ceil (Real.fromInt (Int.+ (prec, 16)) / Real.max (0.5, log2N - log2R)), 4)))
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 64))
              val pRecip = List.rev (List.tabulate (Int.+ (dq, 1), fn i =>
                if Int.<= (i, dp) then List.nth (p, i) else Rational.zero))
              val qRecip = List.rev q
              val pSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) pRecip)
              val qSer = BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) qRecip)
              val rSer = BallSeries.realDivide wp (Int.+ (lim, 2), pSer, qSer)
              val logSer = BallSeries.realLn wp (Int.+ (lim, 2), rSer)
              val logTail = sumLogZetaCoeffs (prec, logSer, primes, nCutSafe, vF, lim, r0Mag, m0Mag, true)
              val tailProd = RealElem.exp wp logTail
              val directProd = List.foldl (fn (pr, acc) =>
                if Int.< (pr, startP) then acc
                else
                  let
                    val prRat = Rational.fromInt pr
                    val qv = evalRatPoly (q, prRat)
                  in
                    if Rational.isZero qv then
                      MathError.raiseError (MathError.DivByZero, "prodEulerRat", "pole at prime")
                    else
                      RealBall.mul wp (acc, RealBall.fromRational wp (Rational./ (evalRatPoly (p, prRat), qv)))
                  end) RealBall.one primes
            in
              RealBall.mul prec (directProd, tailProd)
            end
        end
    end

  (* ---- Certified rational product (prodNumRat) ---- *)

  fun prodNumRat (prec : int) (numCoeffs : Rational.t vector, denCoeffs : Rational.t vector,
                               start : IntInf.int) : ComplexBall.t =
    let
      val () = checkPrec ("prodNumRat", prec)
      val p = trimRatVec numCoeffs
      val q = trimRatVec denCoeffs
    in
      if List.null q then
        MathError.raiseError (MathError.DivByZero, "prodNumRat", "denominator polynomial is zero")
      else if p = q then
        ComplexBall.one
      else
        let
          val dp = ratPolyDegree p
          val dq = ratPolyDegree q
          val diff = ratPolySub (p, q)
          val dDiff = if List.null diff then ~1000000 else ratPolyDegree diff
          val vF = Int.- (dq, dDiff)
        in
          if Int.<= (dq, 0) orelse Int.< (dp, 0) orelse Int.< (vF, 2) then
            MathError.raiseError (MathError.Domain, "prodNumRat", "rational product diverges (need P(x)/Q(x) - 1 = O(x^-2))")
          else
            let
              val pShift = ratPolyShift (p, start)
              val qShift = ratPolyShift (q, start)
              val gq = ratPolyMul (pShift, qShift)
              (* Every root of gq = pShift * qShift is a root of pShift or qShift *)
              val rBound = RealBall.max 64 (cauchyRootBound pShift, cauchyRootBound qShift)
              val (kEven, rCeil, nRaw) = bernoulliKEvenAndN ("prodNumRat", prec, rBound)
              val nCut = Int.min (65536, Int.max (Int.* (4, rCeil), nRaw))
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Int.quot (kEven, 2), 64)))
              fun prodDirect (idx, acc, hitZero) =
                if Int.>= (idx, nCut) then (acc, hitZero)
                else
                  let
                    val x = Rational.fromInt idx
                    val qx = evalRatPoly (qShift, x)
                  in
                    if Rational.isZero qx then
                      MathError.raiseError (MathError.DivByZero, "prodNumRat", "pole at product integer")
                    else
                      let
                        val px = evalRatPoly (pShift, x)
                      in
                        if Rational.isZero px then
                          prodDirect (Int.+ (idx, 1), RealBall.zero, true)
                        else if hitZero then
                          prodDirect (Int.+ (idx, 1), RealBall.zero, true)
                        else
                          prodDirect (Int.+ (idx, 1),
                                      RealBall.mul wp (acc, RealBall.fromRational wp (Rational./ (px, qx))),
                                      false)
                      end
                  end
              val (sDirect, hasZero) = prodDirect (0, RealBall.one, false)
            in
              if hasZero then ComplexBall.zero
              else
                let
                  val nBall = RealBall.fromInt nCut
                  val fAtN = RealBall.fromRational wp (Rational./ (evalRatPoly (pShift, Rational.fromInt nCut),
                                                                   evalRatPoly (qShift, Rational.fromInt nCut)))
                  val s1 = RealBall.mul wp (sDirect, RealBall.sqrt wp fAtN)
                  (* Log-derivative G = (P'*Q - P*Q') / (P*Q) *)
                  val gp = ratPolySub (ratPolyMul (ratPolyDeriv pShift, qShift),
                                       ratPolyMul (pShift, ratPolyDeriv qShift))
                  val gPShift = ratPolyShift (gp, IntInf.fromInt nCut)
                  val gQShift = ratPolyShift (gq, IntInf.fromInt nCut)
                  val serLen = Int.+ (kEven, 2)
                  val gSer = BallSeries.realDivide wp (serLen,
                               BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) gPShift),
                               BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) gQShift))
                  fun emDerivLoop (j, acc) =
                    if Int.> (j, kEven) then acc
                    else
                      let
                        val bj = SpecialBall.bernoulli wp j
                        val c = BallSeries.realCoeff (gSer, Int.- (j, 2))
                        val t = RealBall.divide wp (RealBall.mul wp (bj, c), RealBall.fromInt (Int.* (j, Int.- (j, 1))))
                      in
                        emDerivLoop (Int.+ (j, 2), RealBall.add wp (acc, t))
                      end
                  val s2 = emDerivLoop (2, RealBall.zero)
                  (* int_N^oo log(P/Q)(x) dx = -N * log(P(N)/Q(N)) - int_N^oo x * G(x) dx *)
                  val xgp = Rational.zero :: gp
                  val dgp = ratPolyDegree xgp
                  val dgq = ratPolyDegree gq
                  val nMagLo = Mag.fromIntInfLower (IntInf.fromInt nCut)
                  val nMagUp = Mag.fromInt nCut
                  val r0Int = Int.* (2, rCeil)
                  val r0MagLo = Mag.fromIntInfLower (IntInf.fromInt r0Int)
                  val r0MagUp = Mag.fromInt r0Int
                  val ratioUp = Mag.divide (r0MagUp, nMagLo)
                  val lLim = Int.min (2048, Int.max (32, Int.+ (Real.ceil (Real.fromInt (Int.+ (prec, 16)) /
                                  Real.max (0.5, Real.~ (Math.ln (Mag.toReal ratioUp)) / 0.6931471805599453)), 8)))
                  val xgpRecip = List.rev (List.tabulate (Int.+ (dgq, 1), fn i =>
                    if Int.<= (i, dgp) then List.nth (xgp, i) else Rational.zero))
                  val gqRecip = List.rev gq
                  val xgRecipSer = BallSeries.realDivide wp (Int.+ (lLim, 2),
                                     BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) xgpRecip),
                                     BallSeries.realFromList (List.map (fn c => RealBall.fromRational wp c) gqRecip))
                  val nInv = RealBall.inv wp nBall
                  fun intLoop (m, uPow, acc) =
                    if Int.> (m, lLim) then acc
                    else
                      let
                        val cm = BallSeries.realCoeff (xgRecipSer, m)
                        val t = RealBall.divide wp (RealBall.mul wp (cm, uPow), RealBall.fromInt (Int.- (m, 1)))
                      in
                        intLoop (Int.+ (m, 1), RealBall.mul wp (uPow, nInv), RealBall.add wp (acc, t))
                      end
                  val m0Xg = ratCauchyRecipEnvelope (xgp, gq, r0MagLo)
                  val intTail = Mag.mul (Mag.divide (Mag.mul (m0Xg, nMagUp), Mag.fromIntInfLower (IntInf.fromInt lLim)),
                                         Mag.divide (Mag.pow (ratioUp, Int.+ (lLim, 1)),
                                                     Mag.subLower (Mag.one, ratioUp)))
                  val emRem =
                    let
                      val bkMag = realMagUpper (SpecialBall.bernoulli 64 kEven)
                      val vG = Int.- (dgq, ratPolyDegree gp)
                      val cG = ratCauchyEnvelope (gp, gq)
                      val denomExp = Int.- (Int.+ (kEven, vG), 2)
                    in
                      Mag.divide (Mag.mul2Exp (Mag.mul (bkMag, cG), IntInf.fromInt (Int.- (kEven, 1))),
                                  Mag.mulLower (Mag.fromIntInfLower (IntInf.fromInt denomExp), magPowLower (nMagLo, denomExp)))
                    end
                  val intXg = RealBall.addError (intLoop (2, nInv, RealBall.zero), Mag.add (intTail, emRem))
                  val intLog = RealBall.neg (RealBall.add wp (intXg, RealBall.mul wp (nBall, RealElem.ln wp fAtN)))
                  val res = RealBall.mul prec (s1, RealElem.exp wp (RealBall.sub wp (intLog, s2)))
                in
                  ComplexBall.fromRealBall res
                end
            end
        end
    end

  (* ---- Zagier / Lagrange limit and asymptotic extrapolation ---- *)

  fun zagierParams (prec : int, alphaOpt : RealBall.t option) : RealBall.t * int * int * RealBall.t vector =
    let
      val alpha = case alphaOpt of
                    NONE => RealBall.one
                  | SOME a =>
                      if not (RealBall.isFinite a) orelse not (RealBall.isPositive a) then
                        MathError.raiseError (MathError.Domain, "limitNum", "alpha must be positive")
                      else a
      val aR = realApprox64 alpha
      val c = if aR >= 2.0 then 0.2270
              else if aR >= 1.0 then 0.3318
              else if aR >= 0.5 then 0.6212
              else if aR >= 0.3333 then 1.2
              else 2.5
      val accu = if RealBall.eq (alpha, RealBall.one) = RealBall.SurelyTrue then 1.844434455794
                 else if RealBall.eq (alpha, twoBall) = RealBall.SurelyTrue then 1.186955309668
                 else if aR >= 2.0 then 1.19
                 else if aR >= 1.0 then 1.85
                 else if aR >= 0.5 then 2.65
                 else if aR >= 0.3333 then 3.16
                 else 3.55
      val n = Int.max (6, Real.ceil (c * Real.fromInt prec))
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Real.ceil (accu * Real.fromInt n), 48)))
      val coeffs =
        if RealBall.eq (alpha, RealBall.one) = RealBall.SurelyTrue then
          let
            val arr = Array.array (n, RealBall.zero)
            val c0 = RealBall.inv wp (RealBall.fromIntInf (factIntInf (Int.- (n, 1))))
            val v1 = if Int.rem (n, 2) = 0 then RealBall.neg c0 else c0
            val () = Array.update (arr, 0, v1)
            fun fill (k, prev) =
              if Int.> (k, n) then ()
              else
                let
                  val cur = RealBall.divide wp (RealBall.mul wp (prev, RealBall.fromInt (Int.- (Int.- (k, 1), n))),
                                                RealBall.fromInt k)
                  val scaled = RealBall.mul wp (cur, RealBall.fromIntInf (IntInf.pow (IntInf.fromInt k, n)))
                in
                  Array.update (arr, Int.- (k, 1), scaled);
                  fill (Int.+ (k, 1), cur)
                end
            val () = fill (2, v1)
          in
            Array.vector arr
          end
        else if RealBall.eq (alpha, twoBall) = RealBall.SurelyTrue then
          let
            val arr = Array.array (n, RealBall.zero)
            val fN1 = factIntInf (Int.- (n, 1))
            val denom0 = IntInf.quot (IntInf.* (IntInf.* (fN1, fN1), IntInf.fromInt (Int.* (n, Int.+ (n, 1)))), z2)
            val c0 = RealBall.inv wp (RealBall.fromIntInf denom0)
            val v1 = if Int.rem (n, 2) = 0 then RealBall.neg c0 else c0
            val () = Array.update (arr, 0, v1)
            fun fill (k, prev) =
              if Int.> (k, n) then ()
              else
                let
                  val cur = RealBall.divide wp (RealBall.mul wp (prev, RealBall.fromInt (Int.- (Int.- (k, 1), n))),
                                                RealBall.fromInt (Int.+ (n, k)))
                  val scaled = RealBall.mul wp (cur, RealBall.fromIntInf (IntInf.pow (IntInf.fromInt k, Int.* (2, n))))
                in
                  Array.update (arr, Int.- (k, 1), scaled);
                  fill (Int.+ (k, 1), cur)
                end
            val () = fill (2, v1)
          in
            Array.vector arr
          end
        else
          let
            val us = Vector.tabulate (n, fn k => RealElem.pow wp (RealBall.fromInt (Int.+ (k, 1)), alpha))
          in
            Vector.tabulate (n, fn i =>
              let
                val ui = Vector.sub (us, i)
                fun prodJ (j, acc) =
                  if Int.>= (j, n) then acc
                  else if j = i then prodJ (Int.+ (j, 1), acc)
                  else prodJ (Int.+ (j, 1), RealBall.mul wp (acc, RealBall.sub wp (ui, Vector.sub (us, j))))
              in
                RealBall.divide wp (RealBall.powInt wp (ui, IntInf.fromInt (Int.- (n, 1))), prodJ (0, RealBall.one))
              end)
          end
    in
      (alpha, n, wp, coeffs)
    end

  fun limitNum (prec : int) (f : int -> IntInf.int -> ComplexBall.t, alphaOpt : RealBall.t option) : ComplexBall.t approx =
    let
      val () = checkPrec ("limitNum", prec)
      val (_, n, wp, coeffs) = zagierParams (prec, alphaOpt)
      fun loop (k, acc) =
        if Int.>= (k, n) then acc
        else
          let
            val uk = f wp (IntInf.fromInt (Int.+ (k, 1)))
            val ck = Vector.sub (coeffs, k)
          in
            loop (Int.+ (k, 1), ComplexBall.add wp (acc, ComplexBall.scale wp (ck, uk)))
          end
      val res = loop (0, ComplexBall.zero)
    in
      {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
    end

  fun asympNum (prec : int) (f : int -> IntInf.int -> RealBall.t, alphaOpt : RealBall.t option) : Rational.t list approx =
    let
      val () = checkPrec ("asympNum", prec)
      val (alpha, n, wp, coeffs) = zagierParams (prec, alphaOpt)
      val aR = realApprox64 alpha
      val bStep = 0.9 * (Math.ln (Real.fromInt prec) / 0.6931471805599453) * aR
      val uArr = Array.tabulate (n, fn k => f wp (IntInf.fromInt (Int.+ (k, 1))))
      val nAlpha = Vector.tabulate (n, fn k => RealElem.pow wp (RealBall.fromInt (Int.+ (k, 1)), alpha))
      val maxTerms = 40
      fun extract (i, acc) =
        if Int.>= (i, maxTerms) then List.rev acc
        else
          let
            fun dot (k, sum) =
              if Int.>= (k, n) then sum
              else dot (Int.+ (k, 1), RealBall.add wp (sum, RealBall.mul wp (Vector.sub (coeffs, k), Array.sub (uArr, k))))
            val s = dot (0, RealBall.zero)
            val bitRaw = 0.95 * (Real.fromInt prec - Real.fromInt i * bStep)
          in
            if not (RealBall.isFinite s) orelse not (Real.isFinite bitRaw) orelse bitRaw <= 24.0 then
              List.rev acc
            else
              let
                val bit = Int.max (24, Real.floor bitRaw)
              in
                case BigFloat.toRational (RealBall.mid s) of
                  NONE => List.rev acc
                | SOME mRat =>
                    let
                      val epsRat = Rational.make (z1, IntInf.<< (z1, Word.fromInt (Int.quot (bit, 2))))
                    in
                      case Rational.rationalizeExact (mRat, epsRat) of
                        NONE => List.rev acc
                      | SOME aRat =>
                          let
                            val q = Rational.den aRat
                            val aBall = RealBall.fromRational wp aRat
                            val diff = RealBall.sub wp (s, aBall)
                            val diffQ2 = RealBall.mul wp (RealBall.abs diff,
                                                       RealBall.fromIntInf (IntInf.* (q, q)))
                            val thresh = RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt ~17))
                          in
                            if RealBall.gt (diffQ2, thresh) = RealBall.SurelyTrue then List.rev acc
                            else
                              let
                                fun upd k =
                                  if Int.>= (k, n) then ()
                                  else (Array.update (uArr, k, RealBall.mul wp (RealBall.sub wp (Array.sub (uArr, k), aBall),
                                                                                Vector.sub (nAlpha, k)));
                                        upd (Int.+ (k, 1)))
                              in
                                upd 0;
                                extract (Int.+ (i, 1), aRat :: acc)
                              end
                          end
                    end
              end
          end
    in
      {value = extract (0, []), rigor = MathError.Heuristic}
    end

  fun asympNumRaw (prec : int) (f : int -> IntInf.int -> ComplexBall.t, limitVal : ComplexBall.t,
                                alphaOpt : RealBall.t option) : ComplexBall.t list approx =
    let
      val () = checkPrec ("asympNumRaw", prec)
      val limCheck = limitNum prec (f, alphaOpt)
      val a0Est = #value limCheck
      val nTerms =
        if not (ComplexBall.isFinite limitVal) orelse ComplexBall.overlaps (a0Est, limitVal) then
          Int.min (10, Int.max (4, Int.quot (prec, 20)))
        else
          case RealBall.roundInt (ComplexBall.re limitVal) of
            SOME k => if IntInf.>= (k, z1) andalso IntInf.<= (k, IntInf.fromInt 24) then IntInf.toInt k
                      else Int.min (10, Int.max (4, Int.quot (prec, 20)))
          | NONE => Int.min (10, Int.max (4, Int.quot (prec, 20)))
      val (alpha, n, wpBase, coeffs0) = zagierParams (Int.+ (prec, Int.* (nTerms, 16)), alphaOpt)
      val _ = coeffs0
      val wp = Int.min (BigFloat.maxPrecBits, Int.+ (wpBase, 32))
      val (_, _, _, coeffs) = zagierParams (Int.+ (prec, Int.* (nTerms, 16)), alphaOpt)
      val uArr = Array.tabulate (n, fn k => f wp (IntInf.fromInt (Int.+ (k, 1))))
      val nAlpha = Vector.tabulate (n, fn k => RealElem.pow wp (RealBall.fromInt (Int.+ (k, 1)), alpha))
      val useKnownA0 =
        ComplexBall.isFinite limitVal andalso
        ComplexBall.overlaps (a0Est, limitVal) andalso
        Int.>= (ComplexBall.relAccuracyBits limitVal, Int.quot (prec, 2))
      fun extract (i, acc) =
        if Int.>= (i, nTerms) then List.rev acc
        else
          let
            fun dot (k, sum) =
              if Int.>= (k, n) then sum
              else dot (Int.+ (k, 1), ComplexBall.add wp (sum, ComplexBall.scale wp (Vector.sub (coeffs, k), Array.sub (uArr, k))))
            val a = if i = 0 andalso useKnownA0 then limitVal else dot (0, ComplexBall.zero)
            fun upd k =
              if Int.>= (k, n) then ()
              else (Array.update (uArr, k, ComplexBall.scale wp (Vector.sub (nAlpha, k),
                                                                ComplexBall.sub wp (Array.sub (uArr, k), a)));
                    upd (Int.+ (k, 1)))
            val () = upd 0
          in
            extract (Int.+ (i, 1), ComplexBall.add prec (a, ComplexBall.zero) :: acc)
          end
    in
      {value = extract (0, []), rigor = MathError.Heuristic}
    end

  (* ---- Numerical derivatives (derivNum, Fornberg finite differences + Cauchy fallback) ---- *)

  fun fornbergCoeffs (wpIn : int, m : int, n : int) : RealBall.t vector =
    let
      (* Grid points a_0 = 0, a_1 = -1, a_2 = 1, ..., a_{2n-1} = -n, a_{2n} = n
         Compute weights w_i for f^(m)(0) ~= m! / (2n)! * sum c_i f(a_i * h) *)
      val n2 = Int.* (2, n)
      val wp = Int.max (256, Int.max (wpIn, Int.* (6, m)))
      (* Build polynomial W(y) = prod_{i=1}^n (y - i^2) *)
      fun mulLin (p, r) =
        let
          val len = List.length p
          val pArr = Vector.fromList p
        in
          List.tabulate (Int.+ (len, 1), fn k =>
            let
              val cHigh = if k = 0 then Rational.zero else Vector.sub (pArr, Int.- (k, 1))
              val cLow = if k = len then Rational.zero else Vector.sub (pArr, k)
            in
              Rational.- (cHigh, Rational.* (r, cLow))
            end)
        end
      val wPol =
        let
          fun loop (i, acc) =
            if Int.> (i, n) then acc
            else loop (Int.+ (i, 1), mulLin (acc, Rational.fromIntInf (IntInf.fromInt (Int.* (i, i)))))
        in
          loop (1, [Rational.one])
        end
      fun inflate2 p =
        let
          fun loop ([], acc) = List.rev acc
            | loop ([c], acc) = List.rev (c :: acc)
            | loop (c :: cs, acc) = loop (cs, Rational.zero :: c :: acc)
        in
          loop (p, [])
        end
      fun polyDivLin (p, r) =
        let
          val revP = List.rev p
          fun loop ([], _, acc) = acc
            | loop (c :: cs, carry, acc) =
                let
                  val q = Rational.+ (c, Rational.* (r, carry))
                in
                  if List.null cs then acc else loop (cs, q, q :: acc)
                end
        in
          loop (revP, Rational.zero, [])
        end
      val wInfl = inflate2 wPol
      val cArr = Array.array (Int.+ (n2, 1), Rational.zero)
      (* w(X)/(X - a_i): at i=0, w(X)/X = inflate2(W)(X), so coeff of X^m is coeff of X^m of wInfl *)
      val () =
        let
          val coeff0 = if Int.<= (m, Int.- (List.length wInfl, 1)) then List.nth (wInfl, m) else Rational.zero
          val b0 =
            let
              val num = factIntInf n2
              val den = IntInf.* (factIntInf n, factIntInf n)
              val q = Rational.make (num, den)
            in
              if Int.rem (n, 2) = 1 then Rational.~ q else q
            end
        in
          Array.update (cArr, 0, Rational.* (coeff0, b0))
        end
      fun fillI i =
        if Int.> (i, n) then ()
        else
          let
            val i2 = Rational.fromIntInf (IntInf.fromInt (Int.* (i, i)))
            val u = inflate2 (polyDivLin (wPol, i2))
            (* w(X)/(X^2 - i^2) = X * u(X); w(X)/(X - i) = X*(X + i)*u(X) *)
            val uLen = List.length u
            val uVec = Vector.fromList u
            fun uAt k = if Int.< (k, 0) orelse Int.>= (k, uLen) then Rational.zero else Vector.sub (uVec, k)
            val cmNeg = Rational.- (uAt (Int.- (m, 2)), Rational.* (Rational.fromInt i, uAt (Int.- (m, 1))))
            val cmPos = Rational.+ (uAt (Int.- (m, 2)), Rational.* (Rational.fromInt i, uAt (Int.- (m, 1))))
            val binom =
              let
                val num = factIntInf n2
                val den = IntInf.* (factIntInf (Int.- (n, i)), factIntInf (Int.+ (n, i)))
                val q = Rational.make (num, den)
              in
                if Int.rem (Int.- (n, i), 2) = 1 then Rational.~ q else q
              end
          in
            Array.update (cArr, Int.- (Int.* (2, i), 1), Rational.* (cmNeg, binom));
            Array.update (cArr, Int.* (2, i), Rational.* (cmPos, binom));
            fillI (Int.+ (i, 1))
          end
      val () = fillI 1
      val scale = Rational.make (factIntInf m, factIntInf n2)
    in
      Vector.tabulate (Int.+ (n2, 1), fn j => RealBall.fromRational wp (Rational.* (scale, Array.sub (cArr, j))))
    end

  fun derivNum (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                             z : ComplexBall.t, order : int) : ComplexBall.t approx =
    let
      val () = checkPrec ("derivNum", prec)
    in
      if Int.< (order, 0) then
        MathError.raiseError (MathError.Domain, "derivNum", "derivative order must be non-negative")
      else if Int.> (order, 128) then
        MathError.raiseError (MathError.Budget, "derivNum", "derivative order exceeds budget (128)")
      else if not (ComplexBall.isFinite z) then
        MathError.raiseError (MathError.Domain, "derivNum", "evaluation point must be finite")
      else if order = 0 then
        {value = f prec z, rigor = MathError.Certified}
      else
        let
          val radZ = Mag.max (RealBall.rad (ComplexBall.re z), RealBall.rad (ComplexBall.im z))
          val e = Int.max (8, Int.quot (Int.+ (prec, Int.* (3, Int.* (order, Real.ceil (Math.ln (Real.fromInt (Int.+ (order, 2))) / 0.693147) + 1))),
                                        Int.* (2, order)) + 2)
          val hMag = Mag.from2Exp (IntInf.fromInt (Int.~ e))
        in
          if Mag.compare (radZ, Mag.mul2Exp (hMag, IntInf.fromInt ~4)) = GREATER then
            (* Wide input ball: direct cancellation-free Cauchy contour
               f^(m)(z) = (m! / (2 * R^m)) * int_{-1}^1 exp(-i*m*pi*t) * f(z + R*exp(i*pi*t)) dt *)
            let
              val rExp =
                case Mag.toManExp (Mag.max (Mag.fromReal 0.125, Mag.mul2Exp (radZ, z2))) of
                  SOME {exp, ...} => exp
                | NONE => IntInf.fromInt ~3
              val rBall = RealBall.fromBigFloat (BigFloat.fromManExp (z1, rExp))
              val mFact = RealBall.fromIntInf (factIntInf order)
              val rPowM = RealBall.fromBigFloat (BigFloat.fromManExp (z1, IntInf.* (rExp, IntInf.fromInt order)))
              val negM = RealBall.fromInt (Int.~ order)
              fun cauchyIntegrand p t =
                let
                  val w = ComplexElem.expPiI p t
                  val zPt = ComplexBall.add p (z, ComplexBall.scale p (rBall, w))
                  val phase = ComplexElem.expPiI p (ComplexBall.scale p (negM, t))
                in
                  ComplexBall.mul p (phase, f p zPt)
                end
              val tol = Int.max (8, Int.- (prec, 8))
              val opts : BallCalc.quad_opts = {
                relTolBits = tol,
                absTolBits = tol,
                maxEvals = 16384,
                maxDepth = 16
              }
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
              val cert = BallCalc.integrateComplex wp opts
                           (cauchyIntegrand, ComplexBall.fromRealBall RealBall.negOne,
                            ComplexBall.fromRealBall RealBall.one)
              val intVal =
                if ComplexBall.isFinite cert then cert
                else #value (intNum wp (cauchyIntegrand, Finite RealBall.negOne, Finite RealBall.one, NONE))
              val scaleFac = RealBall.mul2Exp (RealBall.divide wp (mFact, rPowM), IntInf.fromInt ~1)
            in
              {value = ComplexBall.scale prec (scaleFac, intVal), rigor = MathError.Heuristic}
            end
          else if order = 1 then
            let
              val e1 = Int.max (8, Int.+ (Int.quot (prec, 2), 6))
              val zExp =
                case Mag.toManExp (complexMagUpper z) of
                  SOME {exp, ...} =>
                    if IntInf.> (exp, z0) then
                      if IntInf.> (exp, IntInf.fromInt 100000) then 100000 else IntInf.toInt exp
                    else 0
                | NONE => 0
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Int.+ (prec, Int.+ (e1, zExp)), 32))
              val h = ComplexBall.fromRealBall (RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt (Int.~ e1))))
              val fp = f wp (ComplexBall.add wp (z, h))
              val fm = f wp (ComplexBall.sub wp (z, h))
              val diff = ComplexBall.sub wp (fp, fm)
              val res = ComplexBall.mul2Exp (diff, IntInf.fromInt (Int.- (e1, 1)))
            in
              {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
            end
          else
            let
              val n2 = let val t = Int.* (3, order) in if Int.rem (t, 2) = 1 then Int.+ (t, 1) else t end
              val n = Int.quot (n2, 2)
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (Int.+ (prec, Int.* (e, order)), Int.+ (Int.* (4, order), 64)))
              val weights = fornbergCoeffs (wp, order, n)
              val h = RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt (Int.~ e)))
              val sum0 =
                if Int.rem (order, 2) = 1 then ComplexBall.zero
                else ComplexBall.scale wp (Vector.sub (weights, 0), f wp z)
              fun loop (i, acc) =
                if Int.> (i, n) then acc
                else
                  let
                    val step = ComplexBall.fromRealBall (RealBall.mul wp (RealBall.fromInt i, h))
                    val fNeg = f wp (ComplexBall.sub wp (z, step))
                    val fPos = f wp (ComplexBall.add wp (z, step))
                    val wNeg = Vector.sub (weights, Int.- (Int.* (2, i), 1))
                    val wPos = Vector.sub (weights, Int.* (2, i))
                    val t = ComplexBall.add wp (ComplexBall.scale wp (wNeg, fNeg), ComplexBall.scale wp (wPos, fPos))
                  in
                    loop (Int.+ (i, 1), ComplexBall.add wp (acc, t))
                  end
              val raw = loop (1, sum0)
              val res = ComplexBall.mul2Exp (raw, IntInf.fromInt (Int.* (e, order)))
            in
              {value = ComplexBall.add prec (res, ComplexBall.zero), rigor = MathError.Heuristic}
            end
        end
    end

  (* ---- Root finding (solveReal, solveStep) ---- *)

  fun solveReal (prec : int) (f : int -> RealBall.t -> RealBall.t,
                              a : RealBall.t, b : RealBall.t) : RealBall.t approx =
    let
      val () = checkPrec ("solveReal", prec)
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) then
        MathError.raiseError (MathError.Domain, "solveReal", "bracket endpoints must be finite")
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
          val fa = f wp a
          val fb = f wp b
        in
          if not (RealBall.isFinite fa) orelse not (RealBall.isFinite fb) then
            MathError.raiseError (MathError.Domain, "solveReal", "function values at bracket endpoints must be finite")
          else if realBallIsZeroTol (wp, fa) then
            {value = RealBall.add prec (a, RealBall.zero),
             rigor = if RealBall.isZero fa then MathError.Certified else MathError.Heuristic}
          else if realBallIsZeroTol (wp, fb) then
            {value = RealBall.add prec (b, RealBall.zero),
             rigor = if RealBall.isZero fb then MathError.Certified else MathError.Heuristic}
          else if not ((RealBall.isPositive fa andalso RealBall.isNegative fb) orelse
                       (RealBall.isNegative fa andalso RealBall.isPositive fb)) then
            MathError.raiseError (MathError.Domain, "solveReal", "endpoints do not bracket a sign change")
          else
            let
              val r = brentRealRoot (wp, f, a, b)
              val fr = f prec r
              val rig = if RealBall.isZero fr then MathError.Certified else MathError.Heuristic
            in
              {value = RealBall.add prec (r, RealBall.zero), rigor = rig}
            end
        end
    end

  fun solveStep (prec : int) (f : int -> RealBall.t -> RealBall.t,
                              a : RealBall.t, b : RealBall.t, step : RealBall.t) : RealBall.t option approx =
    let
      val () = checkPrec ("solveStep", prec)
    in
      if not (RealBall.isFinite a) orelse not (RealBall.isFinite b) orelse
         not (RealBall.isFinite step) orelse not (RealBall.isPositive step) then
        MathError.raiseError (MathError.Domain, "solveStep", "endpoints must be finite and step positive")
      else
        let
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
          val (a0, b0) = if RealBall.gt (a, b) = RealBall.SurelyTrue then (b, a) else (a, b)
          val maxSteps = 100000
          val span = RealBall.sub wp (b0, a0)
          val estSteps = RealBall.divide 64 (span, step)
        in
          if RealBall.gt (estSteps, RealBall.fromInt maxSteps) = RealBall.SurelyTrue then
            MathError.raiseError (MathError.Budget, "solveStep", "step count exceeds budget")
          else
            let
              val fa0 = f wp a0
              fun scan (xPrev, fPrev, count) =
                if realBallIsZeroTol (wp, fPrev) then
                  SOME {value = SOME (RealBall.add prec (xPrev, RealBall.zero)),
                        rigor = if RealBall.isZero fPrev then MathError.Certified else MathError.Heuristic}
                else if RealBall.ge (xPrev, b0) = RealBall.SurelyTrue orelse Int.>= (count, maxSteps) then
                  NONE
                else
                  let
                    val xNext0 = RealBall.add wp (xPrev, step)
                    val xNext = if RealBall.gt (xNext0, b0) = RealBall.SurelyTrue then b0 else xNext0
                    val fNext = f wp xNext
                  in
                    if realBallIsZeroTol (wp, fNext) then
                      SOME {value = SOME (RealBall.add prec (xNext, RealBall.zero)),
                            rigor = if RealBall.isZero fNext then MathError.Certified else MathError.Heuristic}
                    else if (RealBall.isPositive fPrev andalso RealBall.isNegative fNext) orelse
                            (RealBall.isNegative fPrev andalso RealBall.isPositive fNext) then
                      let
                        val {value = r, rigor = rig} = solveReal prec (f, xPrev, xNext)
                      in
                        SOME {value = SOME r, rigor = rig}
                      end
                    else
                      scan (xNext, fNext, Int.+ (count, 1))
                  end
            in
              case scan (a0, fa0, 0) of
                SOME res => res
              | NONE => {value = NONE, rigor = MathError.Heuristic}
            end
        end
    end

  (* ---- Continued fractions via QD algorithm (contFracInit / contFracEval) ---- *)

  fun contFracInit (terms : RealBall.t vector, maxDepthOpt : int option) : cf_tab =
    let
      val len = Vector.length terms
      val n = case maxDepthOpt of
                NONE => Int.max (0, Int.- (len, 1))
              | SOME d =>
                  if Int.< (d, 0) orelse Int.>= (d, len) then
                    MathError.raiseError (MathError.Domain, "contFracInit", "depth out of range for term vector")
                  else d
      val () =
        if not (Vector.all RealBall.isFinite terms) then
          MathError.raiseError (MathError.Domain, "contFracInit", "terms must be finite")
        else ()
    in
      if len = 0 then {c1 = RealBall.zero, cs = Vector.fromList []}
      else if n = 0 then {c1 = Vector.sub (terms, 0), cs = Vector.fromList []}
      else
        let
          val maxBits = Vector.foldl (fn (b, mx) => Int.max (mx, BigFloat.bitLength (RealBall.mid b))) 128 terms
          val wp = Int.min (BigFloat.maxPrecBits, Int.+ (maxBits, Int.+ (Int.* (4, n), 64)))
          val eArr = Array.array (Int.+ (n, 1), RealBall.zero)
          val qArr = Array.array (n, RealBall.zero)
          val cArr = Array.array (n, RealBall.zero)
          fun initQ k =
            if Int.>= (k, n) then ()
            else
              let
                val mk = Vector.sub (terms, k)
              in
                if RealBall.containsZero mk then
                  MathError.raiseError (MathError.Singular, "contFracInit", "zero term in QD initialization")
                else
                  (Array.update (qArr, k, RealBall.divide wp (Vector.sub (terms, Int.+ (k, 1)), mk));
                   initQ (Int.+ (k, 1)))
              end
          val () = initQ 0
          val lim2 = Int.quot (n, 2)
          fun qdStep j =
            if Int.> (j, lim2) then ()
            else
              let
                val l = Int.- (n, Int.* (2, j))
                val () = Array.update (cArr, Int.- (Int.* (2, j), 2), RealBall.neg (Array.sub (qArr, 0)))
                fun updE k =
                  if Int.> (k, l) then ()
                  else
                    let
                      val eVal = RealBall.sub wp (RealBall.add wp (Array.sub (eArr, Int.+ (k, 1)),
                                                                  Array.sub (qArr, Int.+ (k, 1))),
                                                  Array.sub (qArr, k))
                    in
                      if RealBall.containsZero eVal then
                        MathError.raiseError (MathError.Singular, "contFracInit", "zero divisor in QD algorithm")
                      else
                        (Array.update (eArr, k, eVal); updE (Int.+ (k, 1)))
                    end
                val () = updE 0
                fun updQ k =
                  if Int.>= (k, l) then ()
                  else (Array.update (qArr, k, RealBall.divide wp (RealBall.mul wp (Array.sub (qArr, Int.+ (k, 1)),
                                                                                   Array.sub (eArr, Int.+ (k, 1))),
                                                                  Array.sub (eArr, k)));
                        updQ (Int.+ (k, 1)))
                val () = updQ 0
                val () = Array.update (cArr, Int.- (Int.* (2, j), 1), RealBall.neg (Array.sub (eArr, 0)))
              in
                qdStep (Int.+ (j, 1))
              end
          val () = qdStep 1
          val () = if Int.rem (n, 2) = 1 then Array.update (cArr, Int.- (n, 1), RealBall.neg (Array.sub (qArr, 0))) else ()
        in
          {c1 = Vector.sub (terms, 0), cs = Array.vector cArr}
        end
    end

  fun contFracEval (prec : int) (tab : cf_tab, z : ComplexBall.t) : ComplexBall.t =
    let
      val () = checkPrec ("contFracEval", prec)
    in
      if not (ComplexBall.isFinite z) then ComplexBall.indeterminate
      else
        let
          val cs = #cs tab
          val n = Vector.length cs
          val c1 = ComplexBall.fromRealBall (#c1 tab)
        in
          if n = 0 then ComplexBall.add prec (c1, ComplexBall.zero)
          else
            let
              val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 48))
              fun foldBack (k, acc) =
                if Int.< (k, 0) then acc
                else
                  let
                    val ck = ComplexBall.fromRealBall (Vector.sub (cs, k))
                    val num = ComplexBall.mul wp (ck, z)
                  in
                    foldBack (Int.- (k, 1), ComplexBall.add wp (ComplexBall.one, ComplexBall.divide wp (num, acc)))
                  end
              val denom = foldBack (Int.- (n, 1), ComplexBall.one)
            in
              ComplexBall.divide prec (c1, denom)
            end
        end
    end

  (* ---- Laurent series expansion around z0 via Cauchy DFT (laurentSeries) ---- *)

  fun laurentSeries (prec : int) (f : int -> ComplexBall.t -> ComplexBall.t,
                                  z0 : ComplexBall.t, order : int)
      : {valuation : int, coeffs : ComplexBall.t vector} approx =
    let
      val () = checkPrec ("laurentSeries", prec)
    in
      if Int.< (order, 0) then
        MathError.raiseError (MathError.Domain, "laurentSeries", "order must be non-negative")
      else if Int.> (order, 1024) then
        MathError.raiseError (MathError.Budget, "laurentSeries", "order exceeds budget (1024)")
      else if not (ComplexBall.isFinite z0) then
        MathError.raiseError (MathError.Domain, "laurentSeries", "expansion center must be finite")
      else if order = 0 then
        {value = {valuation = 0, coeffs = Vector.fromList []}, rigor = MathError.Heuristic}
      else
        let
          val maxPole = 8
          (* Pick exact dyadic radius r = 2^(-s) where f is finite on the sample circle *)
          fun pickRadius (s, mPts) =
            if Int.> (s, 16) then (s, mPts)
            else
              let
                val r = RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt (Int.~ s)))
                val wpTest = 64
                val ok =
                  let
                    fun checkJ j =
                      if Int.>= (j, 8) then true
                      else
                        let
                          val arg = RealBall.divide wpTest (RealBall.mul wpTest (RealConst.tau wpTest, RealBall.fromInt j),
                                                            RealBall.fromInt 8)
                          val (sn, cs) = RealElem.sinCos wpTest arg
                          val w = ComplexBall.add wpTest (z0, ComplexBall.scale wpTest (r, ComplexBall.rect (cs, sn)))
                        in
                          ComplexBall.isFinite (f wpTest w) andalso checkJ (Int.+ (j, 1))
                        end
                  in
                    checkJ 0
                  end
              in
                if ok then (s, mPts)
                else pickRadius (Int.+ (s, 1), mPts)
              end
          val minM = Int.max (64, Int.* (2, Int.+ (order, Int.+ (maxPole, 16))))
          val (sRad0, _) = pickRadius (2, minM)
          fun evalAtRadius (sRad : int, mPtsBase : int) =
            let
              val r = RealBall.fromBigFloat (BigFloat.from2Exp (IntInf.fromInt (Int.~ sRad)))
              val lowK = Int.~ maxPole
              val tol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.quot (prec, 2) + 8)))
              val maxHiLimit = Int.+ (order, 128)
              fun runHi (hi : int) =
                let
                  val mPts = Int.max (mPtsBase, Int.* (2, Int.+ (hi, Int.+ (maxPole, 16))))
                  val wp = Int.min (BigFloat.maxPrecBits, Int.+ (prec, Int.+ (Int.* (sRad, Int.+ (hi, maxPole)), 64)))
                  val tau = RealConst.tau wp
                  val roots = Vector.tabulate (mPts, fn j =>
                    let
                      val ang = RealBall.divide wp (RealBall.mul wp (tau, RealBall.fromInt j), RealBall.fromInt mPts)
                      val (sn, cs) = RealElem.sinCos wp ang
                    in
                      ComplexBall.rect (cs, sn)
                    end)
                  val fVals = Vector.tabulate (mPts, fn j =>
                    let
                      val w = ComplexBall.add wp (z0, ComplexBall.scale wp (r, Vector.sub (roots, j)))
                    in
                      f wp w
                    end)
                  val invM = RealBall.inv wp (RealBall.fromInt mPts)
                  fun coeffAt k =
                    let
                      fun sumJ (j, acc) =
                        if Int.>= (j, mPts) then acc
                        else
                          let
                            val rawIdx = Int.rem (Int.* (j, k), mPts)
                            val rootIdx = if Int.< (rawIdx, 0) then Int.+ (rawIdx, mPts) else rawIdx
                            val expNeg = ComplexBall.conj (Vector.sub (roots, rootIdx))
                            val term = ComplexBall.mul wp (Vector.sub (fVals, j), expNeg)
                          in
                            sumJ (Int.+ (j, 1), ComplexBall.add wp (acc, term))
                          end
                      val avg = ComplexBall.scale wp (invM, sumJ (0, ComplexBall.zero))
                    in
                      (* Divide by r^k = 2^(-sRad * k), i.e., multiply by 2^(sRad * k) *)
                      ComplexBall.mul2Exp (avg, IntInf.fromInt (Int.* (sRad, k)))
                    end
                  val allCoeffs = Vector.tabulate (Int.+ (Int.- (hi, lowK), 1), fn idx => coeffAt (Int.+ (lowK, idx)))
                  fun findVal k =
                    if Int.> (k, hi) then Int.+ (hi, 1)
                    else
                      let
                        val ck = Vector.sub (allCoeffs, Int.- (k, lowK))
                      in
                        if not (ComplexBall.containsZero ck) andalso
                           Mag.compare (complexMagUpper ck, tol) = GREATER then k
                        else findVal (Int.+ (k, 1))
                      end
                  val v = findVal lowK
                in
                  if Int.<= (v, hi) andalso Int.<= (Int.+ (v, Int.- (order, 1)), hi) then
                    let
                      val outCoeffs = Vector.tabulate (order, fn i =>
                        ComplexBall.add prec (Vector.sub (allCoeffs, Int.- (Int.+ (v, i), lowK)), ComplexBall.zero))
                    in
                      (v, outCoeffs)
                    end
                  else if Int.>= (hi, maxHiLimit) then
                    (0, Vector.tabulate (order, fn _ => ComplexBall.zero))
                  else
                    let
                      val nextHi =
                        if Int.<= (v, hi) then Int.min (maxHiLimit, Int.+ (v, order))
                        else Int.min (maxHiLimit, Int.+ (hi, Int.max (order, 16)))
                    in
                      runHi nextHi
                    end
                end
            in
              runHi (Int.+ (order, maxPole))
            end
          val sRad = Int.max (sRad0, 3)
          val mPts = Int.max (minM, Int.quot (Int.+ (prec, 32), Int.max (1, sRad)) + order + maxPole + 16)
          val (v1, c1) = evalAtRadius (sRad, mPts)
          val (v2, c2) = evalAtRadius (Int.+ (sRad, 1), mPts)
          val agreed = v1 = v2 andalso
                       let
                         val tol = Mag.from2Exp (IntInf.fromInt (Int.~ (Int.max (16, Int.quot (prec, 2)))))
                         fun chk i =
                           if Int.>= (i, order) then true
                           else
                             let
                               val d = complexMagUpper (ComplexBall.sub prec (Vector.sub (c1, i), Vector.sub (c2, i)))
                               val s = Mag.max (Mag.one, complexMagUpper (Vector.sub (c2, i)))
                             in
                               Mag.compare (d, Mag.mul (tol, s)) <> GREATER andalso chk (Int.+ (i, 1))
                             end
                       in
                         chk 0
                       end
          val (valFinal, coeffsFinal) = if agreed then (v2, c2) else evalAtRadius (Int.+ (sRad, 2), Int.* (2, mPts))
        in
          {value = {valuation = valFinal, coeffs = coeffsFinal}, rigor = MathError.Heuristic}
        end
    end

  (* ---- Complex radix-2 FFT / IFFT ---- *)

  fun isPowerOf2 (n : int) : bool =
    n >= 1 andalso Word.andb (Word.fromInt n, Word.fromInt (n - 1)) = 0w0

  fun log2Exact (n : int) : int =
    let
      fun go (k, acc) = if k <= 1 then acc else go (Int.quot (k, 2), Int.+ (acc, 1))
    in
      go (n, 0)
    end

  fun buildTwiddles (prec : int, oper : string, rootsOf1 : ComplexBall.t vector,
                     n : int, inverse : bool) : ComplexBall.t vector =
    let
      val nr = Vector.length rootsOf1
      val raw =
        if nr = n then rootsOf1
        else if n >= 2 andalso nr = Int.quot (n, 2) then
          Vector.tabulate (n, fn k =>
            if Int.< (k, nr) then Vector.sub (rootsOf1, k)
            else ComplexBall.neg (Vector.sub (rootsOf1, Int.- (k, nr))))
        else if nr = 1 then
          let
            val w1 = Vector.sub (rootsOf1, 0)
            val arr = Array.array (n, ComplexBall.one)
            fun fill k =
              if Int.>= (k, n) then ()
              else (Array.update (arr, k, ComplexBall.mul prec (Array.sub (arr, Int.- (k, 1)), w1));
                    fill (Int.+ (k, 1)))
            val () = fill 1
          in
            Array.vector arr
          end
        else if nr = 0 then
          Vector.tabulate (n, fn k =>
            let
              val kSigned = if inverse then Int.~ k else k
            in
              ComplexElem.expPiI prec
                (ComplexBall.fromRational prec
                  (Rational.make (IntInf.fromInt (Int.* (2, kSigned)), IntInf.fromInt n)))
            end)
        else
          MathError.raiseError (MathError.DimensionMismatch, oper,
            "rootsOf1 vector length must be 0, 1, n/2, or n")
    in
      if not inverse orelse nr = 0 then raw
      else Vector.tabulate (n, fn k =>
        if k = 0 then Vector.sub (raw, 0) else Vector.sub (raw, Int.- (n, k)))
    end

  fun fftCore (prec : int, twiddles : ComplexBall.t vector, v : ComplexBall.t vector)
        : ComplexBall.t vector =
    let
      val n = Vector.length v
      val bits = log2Exact n
      fun bitRev (x0 : int) : int =
        let
          fun go (i, xv, rev) =
            if Int.>= (i, bits) then rev
            else go (Int.+ (i, 1), Int.quot (xv, 2), Int.+ (Int.* (rev, 2), Int.rem (xv, 2)))
        in
          go (0, x0, 0)
        end
      val arr = Array.tabulate (n, fn i => Vector.sub (v, bitRev i))
      fun stage len =
        if Int.> (len, n) then ()
        else
          let
            val half = Int.quot (len, 2)
            val step = Int.quot (n, len)
            fun blockLoop start =
              if Int.>= (start, n) then ()
              else
                let
                  fun butterfly j =
                    if Int.>= (j, half) then ()
                    else
                      let
                        val u = Array.sub (arr, Int.+ (start, j))
                        val w = Vector.sub (twiddles, Int.* (j, step))
                        val t = ComplexBall.mul prec (w, Array.sub (arr, Int.+ (Int.+ (start, j), half)))
                      in
                        Array.update (arr, Int.+ (start, j), ComplexBall.add prec (u, t));
                        Array.update (arr, Int.+ (Int.+ (start, j), half), ComplexBall.sub prec (u, t));
                        butterfly (Int.+ (j, 1))
                      end
                in
                  butterfly 0;
                  blockLoop (Int.+ (start, len))
                end
          in
            blockLoop 0;
            stage (Int.* (len, 2))
          end
      val () = stage 2
    in
      Array.vector arr
    end

  fun fft (prec : int) (rootsOf1 : ComplexBall.t vector, v : ComplexBall.t vector)
        : ComplexBall.t vector =
    let
      val () = checkPrec ("BallAnalysis.fft", prec)
      val n = Vector.length v
    in
      if Int.< (prec, 2) then
        MathError.raiseError (MathError.Precision, "BallAnalysis.fft", "precision must be >= 2 bits")
      else if not (isPowerOf2 n) then
        MathError.raiseError (MathError.Domain, "BallAnalysis.fft",
          "input vector length must be a power of 2")
      else if n = 1 then v
      else
        let
          val tw = buildTwiddles (prec, "BallAnalysis.fft", rootsOf1, n, false)
        in
          fftCore (prec, tw, v)
        end
    end

  fun fftInv (prec : int) (rootsOf1 : ComplexBall.t vector, v : ComplexBall.t vector)
        : ComplexBall.t vector =
    let
      val () = checkPrec ("BallAnalysis.fftInv", prec)
      val n = Vector.length v
    in
      if Int.< (prec, 2) then
        MathError.raiseError (MathError.Precision, "BallAnalysis.fftInv", "precision must be >= 2 bits")
      else if not (isPowerOf2 n) then
        MathError.raiseError (MathError.Domain, "BallAnalysis.fftInv",
          "input vector length must be a power of 2")
      else if n = 1 then v
      else
        let
          val tw = buildTwiddles (prec, "BallAnalysis.fftInv", rootsOf1, n, true)
          val raw = fftCore (prec, tw, v)
          val shiftNeg = IntInf.fromInt (Int.~ (log2Exact n))
        in
          Vector.map (fn z => ComplexBall.mul2Exp (z, shiftNeg)) raw
        end
    end

  (* ---- Continued fractions and best rational approximation on RealBall.t ---- *)

  fun contFracBall (x : RealBall.t, maxTerms : int) : IntInf.int list =
    if not (RealBall.isFinite x) then []
    else
      let
        val rawWp =
          if RealBall.isExact x then
            Int.max (Int.+ (BigFloat.bitLength (RealBall.mid x), 16), 64)
          else
            let
              val rel = RealBall.relAccuracyBits x
              val relSafe = if Int.< (rel, 0) then 0
                            else if Int.> (rel, Int.- (BigFloat.maxPrecBits, 64)) then Int.- (BigFloat.maxPrecBits, 64)
                            else rel
            in
              Int.max (Int.+ (relSafe, 64), 128)
            end
        val wp = Int.min (BigFloat.maxPrecBits, rawWp)
        val limit = if Int.<= (maxTerms, 0) then 10000 else maxTerms
      in
        case (BigFloat.toRational (RealBall.lower wp x), BigFloat.toRational (RealBall.upper wp x)) of
          (SOME loR, SOME hiR) =>
            let
              fun go (lo, hi, cnt, acc) =
                if Int.>= (cnt, limit) then List.rev acc
                else
                  let
                    val aLo = Rational.floor lo
                    val aHi = Rational.floor hi
                  in
                    if aLo <> aHi then List.rev acc
                    else
                      let
                        val aRat = Rational.fromIntInf aLo
                        val rLo = Rational.- (lo, aRat)
                        val rHi = Rational.- (hi, aRat)
                      in
                        if Rational.isZero rLo andalso Rational.isZero rHi then
                          List.rev (aLo :: acc)
                        else if Rational.<= (rLo, Rational.zero) then
                          List.rev (aLo :: acc)
                        else
                          go (Rational.inv rHi, Rational.inv rLo, Int.+ (cnt, 1), aLo :: acc)
                      end
                  end
            in
              go (loR, hiR, 0, [])
            end
        | _ => []
      end

  fun bestAppr (x : RealBall.t, maxDenom : IntInf.int) : Rational.t =
    if IntInf.< (maxDenom, z1) then
      MathError.raiseError (MathError.Domain, "BallAnalysis.bestAppr", "maxDenom must be >= 1")
    else if not (RealBall.isFinite x) then
      MathError.raiseError (MathError.Domain, "BallAnalysis.bestAppr", "input ball must be finite")
    else
      case BigFloat.toRational (RealBall.mid x) of
        NONE => MathError.raiseError (MathError.Domain, "BallAnalysis.bestAppr", "input ball must be finite")
      | SOME r =>
          let
            val a0 = Rational.floor r
            val rem0 = Rational.- (r, Rational.fromIntInf a0)
            fun go (cur, pPrev, qPrev, pCur, qCur) =
              if Rational.isZero cur then Rational.make (pCur, qCur)
              else
                let
                  val invCur = Rational.inv cur
                  val a = Rational.floor invCur
                  val rem = Rational.- (invCur, Rational.fromIntInf a)
                  val pNext = IntInf.+ (IntInf.* (a, pCur), pPrev)
                  val qNext = IntInf.+ (IntInf.* (a, qCur), qPrev)
                in
                  if IntInf.<= (qNext, maxDenom) then
                    go (rem, pCur, qCur, pNext, qNext)
                  else
                    let
                      val m = IntInf.quot (IntInf.- (maxDenom, qPrev), qCur)
                    in
                      if IntInf.<= (m, z0) then Rational.make (pCur, qCur)
                      else
                        let
                          val pSemi = IntInf.+ (pPrev, IntInf.* (m, pCur))
                          val qSemi = IntInf.+ (qPrev, IntInf.* (m, qCur))
                          val rConv = Rational.make (pCur, qCur)
                          val rSemi = Rational.make (pSemi, qSemi)
                        in
                          if Rational.< (Rational.abs (Rational.- (r, rSemi)),
                                         Rational.abs (Rational.- (r, rConv))) then
                            rSemi
                          else
                            rConv
                        end
                    end
                end
          in
            go (rem0, z1, z0, a0, z1)
          end
end
