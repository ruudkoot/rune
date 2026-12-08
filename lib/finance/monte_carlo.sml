(* Correlated multi-currency, multi-asset Monte Carlo engine: Hull-White
   1-Factor short rates with closed-form affine discount bond reconstruction,
   FX diffusion, Equity GBM / Local-Vol / Andersen QE Heston, Cox credit
   defaults, counter-based CRN (`Random.hash`), antithetic variates, and
   Longstaff-Schwartz (`LSM`) backward QR regression
   (docs/plans/lib/finance.md, M9). *)

(* Implements: MONTE_CARLO *)
structure MonteCarlo :> MONTE_CARLO =
struct
  (* ---- Public Constants & Types ---- *)

  val maxScenarioCells : int = 25000000
  val maxStepsPerYearCap : int = 3660
  val maxGridDates : int = 200000
  val maxLsmDegree : int = 6
  val maxLsmCols : int = 32

  type hw1f_params = {meanReversion : real, sigma : real}

  datatype equity_dynamics =
      LognormalGbm
    | DupireLocalVol
    | HestonQe of {
        v0 : real,
        kappa : real,
        theta : real,
        xi : real,
        rhoSpotVar : real
      }

  type model_spec = {
    defaultHw1f : hw1f_params,
    currencyHw1f : (Money.currency * hw1f_params) list,
    equityModels : (string * equity_dynamics) list,
    lsmPolynomialDegree : int
  }

  type config = {
    numPaths : int,
    antithetic : bool,
    seed : Word64.word,
    timeGrid : CivilDate.t vector option,
    maxStepsPerYear : int,
    model : model_spec
  }

  type mc_estimate = {
    mean : Money.amount,
    stdError : real,
    ci95Lo : real,
    ci95Hi : real,
    effectivePaths : int
  }

  val defaultModelSpec : model_spec = {
    defaultHw1f = {meanReversion = 0.05, sigma = 0.01},
    currencyHw1f = [],
    equityModels = [],
    lsmPolynomialDegree = 3
  }

  val defaultConfig : config = {
    numPaths = 4096,
    antithetic = true,
    seed = 0w20260601,
    timeGrid = NONE,
    maxStepsPerYear = 12,
    model = defaultModelSpec
  }

  (* ---- Persistent AVL Map ---- *)

  datatype ('k, 'v) avl =
      AvlEmpty
    | AvlNode of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun avlHeight AvlEmpty = 0
    | avlHeight (AvlNode (h, _, _, _, _)) = h

  fun avlNode (k, v, l, r) =
    AvlNode (1 + Int.max (avlHeight l, avlHeight r), k, v, l, r)

  fun avlRotR (AvlNode (_, k, v, AvlNode (_, lk, lv, ll, lr), r)) =
        avlNode (lk, lv, ll, avlNode (k, v, lr, r))
    | avlRotR t = t

  fun avlRotL (AvlNode (_, k, v, l, AvlNode (_, rk, rv, rl, rr))) =
        avlNode (rk, rv, avlNode (k, v, l, rl), rr)
    | avlRotL t = t

  fun avlBalance (k, v, l, r) =
    let
      val bf = avlHeight l - avlHeight r
    in
      if bf > 1 then
        case l of
          AvlNode (_, _, _, ll, lr) =>
            if avlHeight ll >= avlHeight lr then avlRotR (avlNode (k, v, l, r))
            else avlRotR (avlNode (k, v, avlRotL l, r))
        | AvlEmpty => avlNode (k, v, l, r)
      else if bf < ~1 then
        case r of
          AvlNode (_, _, _, rl, rr) =>
            if avlHeight rr >= avlHeight rl then avlRotL (avlNode (k, v, l, r))
            else avlRotL (avlNode (k, v, l, avlRotR r))
        | AvlEmpty => avlNode (k, v, l, r)
      else
        avlNode (k, v, l, r)
    end

  fun avlInsert (cmp, t, k, v) =
    case t of
      AvlEmpty => AvlNode (1, k, v, AvlEmpty, AvlEmpty)
    | AvlNode (_, tk, tv, l, r) =>
        (case cmp (k, tk) of
           LESS => avlBalance (tk, tv, avlInsert (cmp, l, k, v), r)
         | GREATER => avlBalance (tk, tv, l, avlInsert (cmp, r, k, v))
         | EQUAL => avlNode (k, v, l, r))

  fun avlFind (cmp, t, k) =
    case t of
      AvlEmpty => NONE
    | AvlNode (_, tk, tv, l, r) =>
        (case cmp (k, tk) of
           LESS => avlFind (cmp, l, k)
         | GREATER => avlFind (cmp, r, k)
         | EQUAL => SOME tv)

  (* ---- General Utilities & Validation ---- *)

  val stdNormal : Dist.t = Dist.Normal {mu = 0.0, sigma = 1.0}
  val z95 : real = 1.959963984540054

  fun fail (whereName : string, msg : string) : 'a =
    raise Money.FinanceError ("MonteCarlo." ^ whereName ^ ": " ^ msg)

  fun clamp (x : real, lo : real, hi : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun ln1p (u : real) : real =
    if Real.abs u < 1.0e~4 then
      u * (1.0 - u * (0.5 - u * (1.0 / 3.0 - u * (0.25 - u * (0.2 - u / 6.0)))))
    else
      Math.ln (1.0 + u)

  fun act365Frac (asOf : CivilDate.t, d : CivilDate.t) : real =
    Real.fromInt (CivilDate.diffDays (asOf, d)) / 365.0

  fun sortAndDedup cmp xs =
    let
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xt, y :: yt) =
            (case cmp (x, y) of
               LESS => x :: merge (xt, y :: yt)
             | GREATER => y :: merge (x :: xt, yt)
             | EQUAL => x :: merge (xt, yt))
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val (l, r) = split (ys, [], [])
            in merge (msort l, msort r) end
    in
      msort xs
    end

  fun validateHw1f (whereName : string, {meanReversion, sigma} : hw1f_params) : unit =
    if not (Real.isFinite meanReversion) orelse meanReversion <= 0.0 then
      fail (whereName, "HW1F meanReversion must be finite and strictly positive")
    else if not (Real.isFinite sigma) orelse sigma < 0.0 then
      fail (whereName, "HW1F sigma must be finite and non-negative")
    else ()

  fun validateEquityDynamics (whereName : string, dyn : equity_dynamics) : unit =
    case dyn of
      LognormalGbm => ()
    | DupireLocalVol => ()
    | HestonQe {v0, kappa, theta, xi, rhoSpotVar} =>
        if not (Real.isFinite v0) orelse v0 < 0.0 then
          fail (whereName, "Heston v0 must be finite and non-negative")
        else if not (Real.isFinite kappa) orelse kappa <= 0.0 then
          fail (whereName, "Heston kappa must be finite and strictly positive")
        else if not (Real.isFinite theta) orelse theta < 0.0 then
          fail (whereName, "Heston theta must be finite and non-negative")
        else if not (Real.isFinite xi) orelse xi < 0.0 then
          fail (whereName, "Heston xi must be finite and non-negative")
        else if not (Real.isFinite rhoSpotVar) orelse Real.abs rhoSpotVar >= 1.0 then
          fail (whereName, "Heston rhoSpotVar must be finite with |rhoSpotVar| < 1.0")
        else ()

  fun validateLsmDegree (whereName : string, deg : int) : unit =
    if deg < 0 orelse deg > maxLsmDegree then
      fail (whereName, "lsmPolynomialDegree must be in 0.." ^ Int.toString maxLsmDegree)
    else ()

  fun validateConfig (whereName : string, cfg : config) : unit =
    let
      val () =
        if #numPaths cfg < 1 then
          fail (whereName, "numPaths must be >= 1")
        else if #maxStepsPerYear cfg < 1 orelse #maxStepsPerYear cfg > maxStepsPerYearCap then
          fail (whereName, "maxStepsPerYear must be in 1.." ^ Int.toString maxStepsPerYearCap)
        else ()
      val m = #model cfg
      val () = validateLsmDegree (whereName, #lsmPolynomialDegree m)
      val () = validateHw1f (whereName, #defaultHw1f m)
      val () = List.app (fn (_, hw) => validateHw1f (whereName, hw)) (#currencyHw1f m)
      val () = List.app (fn (_, dyn) => validateEquityDynamics (whereName, dyn)) (#equityModels m)
    in
      ()
    end

  fun validateDates (whereName : string, asOf : CivilDate.t, dates : CivilDate.t vector) : unit =
    let
      val n = Vector.length dates
      val () =
        if n < 1 then fail (whereName, "dates must contain at least one date")
        else if CivilDate.compare (Vector.sub (dates, 0), asOf) = LESS then
          fail (whereName, "first simulation date precedes market asOf")
        else ()
      fun go i =
        if i >= n then ()
        else if CivilDate.compare (Vector.sub (dates, i - 1), Vector.sub (dates, i)) <> LESS then
          fail (whereName, "simulation dates must be strictly ascending")
        else go (i + 1)
    in
      go 1
    end

  (* ---- Counter-Based Common Random Numbers (CRN) ---- *)

  val fnvOffset64 : Word64.word = 0wxCBF29CE484222325
  val fnvPrime64  : Word64.word = 0wx100000001B3
  val crnMultFact : Word64.word = 0wx94D049BB133111EB
  val crnMultSub  : Word64.word = 0wxD6E8FEB86659FD93
  val crnMultStep : Word64.word = 0wx9E3779B97F4A7C15
  val crnMultPath : Word64.word = 0wxBF58476D1CE4E5B9
  val mask27      : Word64.word = 0wx7FFFFFF
  val scale27     : real = 134217728.0
  val inv2p53     : real = 1.0 / 9007199254740992.0

  fun fnv1a64 (s : string) : Word64.word =
    let
      val n = String.size s
      fun go (i, h) =
        if i >= n then h
        else
          let
            val b = Word64.fromInt (Char.ord (String.sub (s, i)))
            val h1 = Word64.* (Word64.xorb (h, b), fnvPrime64)
          in
            go (i + 1, h1)
          end
    in
      go (0, fnvOffset64)
    end

  fun crnFactorKey (seed : Word64.word, factorName : string, subStream : Word64.word) : Word64.word =
    let
      val tag = fnv1a64 factorName
      val h0 = Random.hash (Word64.+ (seed, Word64.* (tag, crnMultFact)))
    in
      Random.hash (Word64.xorb (h0, Word64.* (Word64.+ (subStream, 0w1), crnMultSub)))
    end

  fun crnStepKey (factorKey : Word64.word, stepIdx : int) : Word64.word =
    let
      val ws = Word64.fromInt stepIdx
    in
      Random.hash (Word64.xorb (factorKey, Word64.* (Word64.+ (ws, 0w1), crnMultStep)))
    end

  fun crnDrawWord (stepKey : Word64.word, basePathIdx : int) : Word64.word =
    let
      val wp = Word64.fromInt basePathIdx
    in
      Random.hash (Word64.xorb (stepKey, Word64.* (Word64.+ (wp, 0w1), crnMultPath)))
    end

  fun wordToUniform (w : Word64.word) : real =
    let
      val top53 = Word64.>> (w, 0w11)
      val lo = Word64.toInt (Word64.andb (top53, mask27))
      val hi = Word64.toInt (Word64.>> (top53, 0w27))
    in
      (Real.fromInt hi * scale27 + Real.fromInt lo + 0.5) * inv2p53
    end

  fun wordToNormal (w : Word64.word) : real =
    Dist.quantile stdNormal (wordToUniform w)

  (* Exact Exponential(1) default threshold H = -ln(1 - Phi(z)) = -ln(Phi(-z))
     without cancellation in either tail. *)
  fun expTargetFromNormal (z : real) : real =
    if z <= 0.0 then
      let val u = Dist.cdf stdNormal z
      in ~(ln1p (~u)) end
    else
      let val s = Dist.sf stdNormal z
      in ~(Math.ln (Real.max (1.0e~300, s))) end

  (* ---- Hull-White 1F (G1++ / Brigo-Mercurio) Exact Formulas ---- *)

  (* B(u) = (1 - exp(-a * u)) / a with smooth Taylor series near a * u = 0. *)
  fun hw1fB (a : real, u : real) : real =
    if u <= 0.0 then 0.0
    else
      let
        val z = a * u
      in
        if z < 1.0e~3 then
          u * (1.0 - z * (0.5 - z * (1.0 / 6.0 - z * (1.0 / 24.0 - z * (1.0 / 120.0 - z / 720.0)))))
        else
          (1.0 - Math.exp (~z)) / a
      end

  (* C(u) = (u - B(u)) / a = int_0^u B(s) ds, used for foreign-rate quanto drift. *)
  fun hw1fC (a : real, u : real) : real =
    if u <= 0.0 then 0.0
    else
      let
        val z = a * u
      in
        if z < 1.0e~3 then
          u * u * (0.5 - z * (1.0 / 6.0 - z * (1.0 / 24.0 - z * (1.0 / 120.0 - z / 720.0))))
        else
          (u - hw1fB (a, u)) / a
      end

  (* V_r(0, u) = (sigma^2 / a^2) * (u - 2 * B(u) + (1 - exp(-2 * a * u)) / (2 * a)) *)
  fun hw1fVr ({meanReversion = a, sigma} : hw1f_params, u : real) : real =
    if u <= 0.0 orelse Real.== (sigma, 0.0) then 0.0
    else
      let
        val z = a * u
        val s2 = sigma * sigma
      in
        if z < 1.0e~3 then
          s2 * u * u * u * (1.0 / 3.0 - z * (0.25 - z * (7.0 / 60.0 - z * (1.0 / 24.0 - z * (31.0 / 2520.0)))))
        else
          let
            val b = (1.0 - Math.exp (~z)) / a
            val term2 = (1.0 - Math.exp (~2.0 * z)) / (2.0 * a)
          in
            Real.max (0.0, (s2 / (a * a)) * (u - 2.0 * b + term2))
          end
      end

  (* Conditional variance of x(t + dt) given x(t): (sigma^2 / (2 * a)) * (1 - exp(-2 * a * dt)) *)
  fun hw1fVarX ({meanReversion = a, sigma} : hw1f_params, dt : real) : real =
    if dt <= 0.0 orelse Real.== (sigma, 0.0) then 0.0
    else
      let
        val z = a * dt
        val s2 = sigma * sigma
      in
        if 2.0 * z < 1.0e~3 then
          s2 * dt * (1.0 - z * (1.0 - z * (2.0 / 3.0 - z * (1.0 / 3.0 - z * (2.0 / 15.0)))))
        else
          Real.max (0.0, (s2 / (2.0 * a)) * (1.0 - Math.exp (~2.0 * z)))
      end

  (* ---- Simulation Time Grid Builder ---- *)

  fun buildTimeGrid ({asOf, horizon, requiredDates, maxStepsPerYear} : {
        asOf : CivilDate.t,
        horizon : CivilDate.t,
        requiredDates : CivilDate.t vector,
        maxStepsPerYear : int
      }) : CivilDate.t vector =
    let
      val whereName = "buildTimeGrid"
      val () =
        if CivilDate.compare (horizon, asOf) = LESS then
          fail (whereName, "horizon precedes asOf")
        else if maxStepsPerYear < 1 orelse maxStepsPerYear > maxStepsPerYearCap then
          fail (whereName, "maxStepsPerYear must be in 1.." ^ Int.toString maxStepsPerYearCap)
        else ()
      val maxGapDays = Int.max (1, Real.floor (365.25 / Real.fromInt maxStepsPerYear))
      val filteredReq =
        Vector.foldl (fn (d, acc) =>
          if CivilDate.compare (d, asOf) <> LESS andalso CivilDate.compare (d, horizon) <> GREATER then
            d :: acc
          else acc) [asOf, horizon] requiredDates
      val anchors = sortAndDedup CivilDate.compare filteredReq
      (* Count total dates before allocating the output grid. *)
      fun countTotal ([], acc) = acc
        | countTotal ([_], acc) = acc
        | countTotal (d1 :: (rest as d2 :: _), acc) =
            let
              val days = CivilDate.diffDays (d1, d2)
              val subSteps =
                if days <= maxGapDays then 1
                else (days + maxGapDays - 1) div maxGapDays
            in
              countTotal (rest, IntInf.+ (acc, IntInf.fromInt subSteps))
            end
      val totalDatesInf = countTotal (anchors, IntInf.fromInt 1)
      val () =
        if IntInf.> (totalDatesInf, IntInf.fromInt maxGridDates) then
          fail (whereName, "time grid size exceeds maximum bound (" ^ Int.toString maxGridDates ^ ")")
        else ()
      val totalDates = IntInf.toInt totalDatesInf
      val outArr : CivilDate.t Array.array = Array.array (totalDates, asOf)
      fun fillAnchors ([], _) = ()
        | fillAnchors ([dLast], pos) = Array.update (outArr, pos, dLast)
        | fillAnchors (d1 :: (rest as d2 :: _), pos) =
            let
              val () = Array.update (outArr, pos, d1)
              val days = CivilDate.diffDays (d1, d2)
              val subSteps =
                if days <= maxGapDays then 1
                else (days + maxGapDays - 1) div maxGapDays
              val daysInf = IntInf.fromInt days
              val subInf = IntInf.fromInt subSteps
              fun fillSub i =
                if i >= subSteps then ()
                else
                  let
                    val off = IntInf.toInt (IntInf.div (IntInf.* (IntInf.fromInt i, daysInf), subInf))
                    val dMid =
                      (CivilDate.addDays (d1, off))
                      handle CivilDate.CalendarError msg => fail (whereName, msg)
                  in
                    Array.update (outArr, pos + i, dMid);
                    fillSub (i + 1)
                  end
              val () = fillSub 1
            in
              fillAnchors (rest, pos + subSteps)
            end
      val () = fillAnchors (anchors, 0)
    in
      Array.vector outArr
    end

  (* ---- Scenario Cube Internal Representation ---- *)

  type ccy_cube = {
    ccy : Money.currency,
    hw : hw1f_params,
    discCurve : YieldCurve.t,
    p0Grid : real vector,
    vrGrid : real vector,
    xState : real Array.array,
    numeraire : real Array.array,
    fxToPivot : real Array.array option
  }

  type eq_cube = {
    ticker : string,
    currency : Money.currency,
    spot0 : real,
    spots : real Array.array,
    vars : real Array.array option
  }

  type cr_cube = {
    entityId : string,
    curve : CreditCurve.t,
    cumHazardGrid : real vector,
    targetH : real Array.array
  }

  type scenario_cube = {
    asOf : CivilDate.t,
    dates : CivilDate.t vector,
    times : real vector,
    numPaths : int,
    antithetic : bool,
    pivotCcy : Money.currency,
    pivotIdx : int,
    ccyVec : ccy_cube vector,
    ccyMap : (Money.currency, int) avl,
    eqVec : eq_cube vector,
    eqMap : (string, int) avl,
    crVec : cr_cube vector,
    crMap : (string, int) avl
  }

  (* ---- Market Lookup Helpers ---- *)

  fun tryOpt (f : unit -> 'a) : 'a option =
    SOME (f ()) handle Money.FinanceError _ => NONE

  fun containsUpperSubstr (haystack : string, needle : string) : bool =
    let
      val h = String.map Char.toUpper haystack
      val nd = String.map Char.toUpper needle
      val hn = String.size h
      val nn = String.size nd
      fun matchAt (i, j) =
        if j >= nn then true
        else if String.sub (h, i + j) = String.sub (nd, j) then matchAt (i, j + 1)
        else false
      fun scan i =
        if i + nn > hn then false
        else if matchAt (i, 0) then true
        else scan (i + 1)
    in
      if nn = 0 then true else scan 0
    end

  fun resolveCurrencyDiscountCurve (
      whereName : string,
      market : Market.t,
      depCurveIds : string list,
      ccy : Money.currency,
      zeroHorizon : bool
    ) : YieldCurve.t =
    case tryOpt (fn () => Market.discountCurveForCurrency (market, ccy)) of
      SOME yc => yc
    | NONE =>
        let
          fun findInDeps [] = NONE
            | findInDeps (cid :: rest) =
                (case tryOpt (fn () => Market.yieldCurve (market, cid)) of
                   SOME yc => if YieldCurve.currency yc = ccy then SOME yc else findInDeps rest
                 | NONE => findInDeps rest)
        in
          case findInDeps depCurveIds of
            SOME yc => yc
          | NONE =>
              if zeroHorizon then
                YieldCurve.flat {
                  id = Money.currencyCode ccy ^ "-ZERO-TMP",
                  currency = ccy,
                  asOf = Market.asOf market,
                  continuousRate = 0.0,
                  dayCount = BusinessCalendar.Act365Fixed
                }
              else
                fail (whereName, "no discount yield curve found for currency " ^ Money.currencyCode ccy)
        end

  fun resolveFxVolSurface (
      market : Market.t,
      depVolIds : string list,
      eqVolIds : string list,
      c : Money.currency,
      pivot : Money.currency,
      singleFxPair : bool
    ) : (VolSurface.t * bool) option =
    let
      val cCode = Money.currencyCode c
      val pCode = Money.currencyCode pivot
      val candidates : (string * bool) list = [
        (cCode ^ pCode ^ "-VOL", false),
        (pCode ^ cCode ^ "-VOL", true),
        (cCode ^ "/" ^ pCode ^ "-VOL", false),
        (pCode ^ "/" ^ cCode ^ "-VOL", true),
        (cCode ^ pCode, false),
        (pCode ^ cCode, true),
        (cCode ^ "/" ^ pCode, false),
        (pCode ^ "/" ^ cCode, true),
        ("FX-" ^ cCode ^ pCode, false),
        ("FX-" ^ pCode ^ cCode, true),
        ("FX:" ^ cCode ^ "/" ^ pCode, false),
        ("FX:" ^ pCode ^ "/" ^ cCode, true)
      ]
      fun tryCands [] = NONE
        | tryCands ((sid, isInv) :: rest) =
            (case tryOpt (fn () => Market.volSurface (market, sid)) of
               SOME s =>
                 (case VolSurface.quoteType s of
                    VolSurface.LognormalBlack => SOME (s, isInv)
                  | VolSurface.NormalBachelier => tryCands rest)
             | NONE => tryCands rest)
    in
      case tryCands candidates of
        SOME res => SOME res
      | NONE =>
          let
            fun isEqVol sid = List.exists (fn e => e = sid) eqVolIds
            val nonEqVols =
              List.foldr (fn (sid, acc) =>
                if isEqVol sid then acc
                else
                  case tryOpt (fn () => Market.volSurface (market, sid)) of
                    SOME s =>
                      (case VolSurface.quoteType s of
                         VolSurface.LognormalBlack => (sid, s) :: acc
                       | VolSurface.NormalBachelier => acc)
                  | NONE => acc) [] depVolIds
            fun findNamed [] = NONE
              | findNamed ((sid, s) :: rest) =
                  if containsUpperSubstr (sid, cCode) andalso containsUpperSubstr (sid, pCode) then
                    SOME (s, false)
                  else findNamed rest
          in
            case findNamed nonEqVols of
              SOME res => SOME res
            | NONE =>
                if singleFxPair then
                  (case nonEqVols of
                     [(_, s)] => SOME (s, false)
                   | _ => NONE)
                else NONE
          end
    end

  fun lookupHw1f (model : model_spec, ccy : Money.currency) : hw1f_params =
    let
      fun go [] = #defaultHw1f model
        | go ((c, hw) :: rest) = if c = ccy then hw else go rest
    in
      go (#currencyHw1f model)
    end

  fun lookupEqModel (model : model_spec, ticker : string) : equity_dynamics =
    let
      fun go [] = LognormalGbm
        | go ((t, d) :: rest) = if t = ticker then d else go rest
    in
      go (#equityModels model)
    end

  fun factorPresentInCorr (cm : Market.correlation_matrix, name : string) : bool =
    let
      val fs = Market.correlationFactors cm
      val n = Vector.length fs
      fun go i =
        if i >= n then false
        else if Vector.sub (fs, i) = name then true
        else go (i + 1)
    in
      go 0
    end

  (* ---- Joint Multi-Factor Simulation ---- *)

  fun simulate (cfg : config) ({market, dependencies, dates} : {
        market : Market.t,
        dependencies : Money.market_id_set,
        dates : CivilDate.t vector
      }) : scenario_cube =
    let
      val whereName = "simulate"
      val () = validateConfig (whereName, cfg)
      val asOf = Market.asOf market
      val () = validateDates (whereName, asOf, dates)
      val numPaths = #numPaths cfg
      val antithetic = #antithetic cfg
      val seed = #seed cfg
      val model = #model cfg
      val numSteps = Vector.length dates
      val zeroHorizon = CivilDate.compare (Vector.sub (dates, numSteps - 1), asOf) = EQUAL

      (* 1. Collect all active market objects from dependencies. *)
      val depList = Money.idsToList dependencies
      val (ccyRaw, eqRaw, crRaw, depCurveIds, depVolIds) =
        List.foldl (fn (id, (cs, es, crs, cids, vids)) =>
          case id of
            Money.YieldCurveId cid =>
              let val yc = Market.yieldCurve (market, cid)
              in (YieldCurve.currency yc :: cs, es, crs, cid :: cids, vids) end
          | Money.FxSpotId (b, q) =>
              (b :: q :: cs, es, crs, cids, vids)
          | Money.EquitySpotId tkr =>
              let
                val eq = Market.equity (market, tkr)
                val yc = Market.yieldCurve (market, #discountCurveId eq)
              in
                (#currency eq :: YieldCurve.currency yc :: cs, tkr :: es, crs,
                 #discountCurveId eq :: cids, #volSurfaceId eq :: vids)
              end
          | Money.DividendCurveId tkr =>
              (case tryOpt (fn () => Market.equity (market, tkr)) of
                 SOME eq =>
                   let val yc = Market.yieldCurve (market, #discountCurveId eq)
                   in (#currency eq :: YieldCurve.currency yc :: cs, tkr :: es, crs,
                       #discountCurveId eq :: cids, #volSurfaceId eq :: vids) end
               | NONE => (cs, es, crs, cids, vids))
          | Money.CreditCurveId eid =>
              let val cc = Market.creditCurve (market, eid)
              in (CreditCurve.currency cc :: cs, es, eid :: crs, cids, vids) end
          | Money.VolSurfaceId sid =>
              (cs, es, crs, cids, sid :: vids)
          | Money.CorrelationMatrixId =>
              (cs, es, crs, cids, vids))
          ([], [], [], [], []) depList

      val sortedCcys0 = sortAndDedup Money.compareCurrency ccyRaw
      val sortedCcys =
        case sortedCcys0 of
          [] => [Money.usd]
        | xs => xs
      val pivotCcy =
        if List.exists (fn c => c = Money.usd) sortedCcys then Money.usd
        else List.hd sortedCcys
      (* Place pivotCcy first so adding unrelated currencies never shifts pivot's Cholesky row. *)
      val orderedCcys = pivotCcy :: List.filter (fn c => c <> pivotCcy) sortedCcys
      val sortedEqs = sortAndDedup String.compare eqRaw
      val sortedCrs = sortAndDedup String.compare crRaw

      val nCcy = List.length orderedCcys
      val nFx = nCcy - 1
      val nEq = List.length sortedEqs
      val nCr = List.length sortedCrs
      val nHestonVar =
        List.foldl (fn (tkr, acc) =>
          case lookupEqModel (model, tkr) of
            HestonQe _ => acc + 1
          | _ => acc) 0 sortedEqs
      val numFactors = Int.max (1, nCcy + nFx + nEq + nHestonVar + nCr)

      (* 2. BOMB GUARD BEFORE ANY LARGE ALLOCATION. *)
      val cellCount =
        IntInf.* (IntInf.* (IntInf.fromInt numPaths, IntInf.fromInt numSteps), IntInf.fromInt numFactors)
      val () =
        if IntInf.> (cellCount, IntInf.fromInt maxScenarioCells) then
          fail (whereName, "scenario cells (" ^ IntInf.toString cellCount
                ^ ") exceed maxScenarioCells (" ^ Int.toString maxScenarioCells ^ ")")
        else ()

      (* 3. Resolve currency curves, FX spots/vols, equities, and credit curves. *)
      val times = Vector.tabulate (numSteps, fn k => act365Frac (asOf, Vector.sub (dates, k)))
      val ccyVecMeta = Vector.fromList (List.map (fn c =>
        let
          val hw = lookupHw1f (model, c)
          val disc = resolveCurrencyDiscountCurve (whereName, market, depCurveIds, c, zeroHorizon)
          val p0Grid = Vector.tabulate (numSteps, fn k => YieldCurve.discount (disc, Vector.sub (dates, k)))
          val vrGrid = Vector.tabulate (numSteps, fn k => hw1fVr (hw, Vector.sub (times, k)))
        in
          (c, hw, disc, p0Grid, vrGrid)
        end) orderedCcys)

      val ccyMap : (Money.currency, int) avl =
        let
          fun go (i, acc) =
            if i >= nCcy then acc
            else go (i + 1, avlInsert (Money.compareCurrency, acc, #1 (Vector.sub (ccyVecMeta, i)), i))
        in
          go (0, AvlEmpty)
        end

      val eqDataVec = Vector.fromList (List.map (fn tkr => Market.equity (market, tkr)) sortedEqs)
      val eqVolIds = List.map (fn tkr => #volSurfaceId (Market.equity (market, tkr))) sortedEqs
      val eqMap : (string, int) avl =
        let
          fun go (i, acc) =
            if i >= nEq then acc
            else go (i + 1, avlInsert (String.compare, acc, #ticker (Vector.sub (eqDataVec, i)), i))
        in
          go (0, AvlEmpty)
        end

      val crCurveVec = Vector.fromList (List.map (fn eid => Market.creditCurve (market, eid)) sortedCrs)
      val crMap : (string, int) avl =
        let
          fun go (i, acc) =
            if i >= nCr then acc
            else go (i + 1, avlInsert (String.compare, acc, CreditCurve.entityId (Vector.sub (crCurveVec, i)), i))
        in
          go (0, AvlEmpty)
        end

      (* FX initial spots X_{c/pivot}(0) and FX vol surfaces for ccy index 1..nCcy-1. *)
      val fxMetaVec = Vector.tabulate (nFx, fn fi =>
        let
          val c = #1 (Vector.sub (ccyVecMeta, fi + 1))
          val s0 = Market.fxSpot (market, c, pivotCcy)
          val volOpt = resolveFxVolSurface (market, depVolIds, eqVolIds, c, pivotCcy, nFx = 1)
        in
          (c, s0, volOpt)
        end)

      (* 4. Build Brownian factor list, correlation lookup names/signs, and sparse Cholesky L. *)
      val cm = Market.correlations market
      val irFactorInfos =
        List.tabulate (nCcy, fn ci =>
          let
            val c = #1 (Vector.sub (ccyVecMeta, ci))
            val nm = "IR:" ^ Money.currencyCode c
          in
            (nm, nm, 1.0)
          end)
      val fxFactorInfos =
        List.tabulate (nFx, fn fi =>
          let
            val c = #1 (Vector.sub (fxMetaVec, fi))
            val canonNm = "FX:" ^ Money.currencyCode c ^ "/" ^ Money.currencyCode pivotCcy
            val revNm = "FX:" ^ Money.currencyCode pivotCcy ^ "/" ^ Money.currencyCode c
            val (corrNm, corrSgn) =
              if factorPresentInCorr (cm, canonNm) then (canonNm, 1.0)
              else if factorPresentInCorr (cm, revNm) then (revNm, ~1.0)
              else (canonNm, 1.0)
          in
            (canonNm, corrNm, corrSgn)
          end)
      val eqFactorInfos =
        List.tabulate (nEq, fn ei =>
          let
            val tkr = #ticker (Vector.sub (eqDataVec, ei))
            val nm = "EQ:" ^ tkr
          in
            (nm, nm, 1.0)
          end)
      val crFactorInfos =
        List.tabulate (nCr, fn cri =>
          let
            val eid = CreditCurve.entityId (Vector.sub (crCurveVec, cri))
            val nm = "CR:" ^ eid
          in
            (nm, nm, 1.0)
          end)

      val brownianInfos = Vector.fromList (irFactorInfos @ fxFactorInfos @ eqFactorInfos @ crFactorInfos)
      val nBrown = Vector.length brownianInfos
      val irOff = 0
      val fxOff = nCcy
      val eqOff = nCcy + nFx
      val crOff = nCcy + nFx + nEq

      (* Pairwise correlations for active Brownian factors. *)
      fun pairCorr (i : int, j : int) : real =
        if i = j then 1.0
        else
          let
            val (_, ci, si) = Vector.sub (brownianInfos, i)
            val (_, cj, sj) = Vector.sub (brownianInfos, j)
          in
            clamp (si * sj * Market.correlationOf (cm, ci, cj), ~1.0, 1.0)
          end

      val hasNonZeroOffDiag =
        let
          fun scan (i, j) =
            if i >= nBrown then false
            else if j >= nBrown then scan (i + 1, i + 2)
            else if Real.abs (pairCorr (i, j)) > 1.0e~15 then true
            else scan (i, j + 1)
        in
          scan (0, 1)
        end

      (* Sparse lower-triangular Cholesky rows: for row i, vector of (j, L_ij) with |L_ij| > 1e-15. *)
      val sparseChol : (int * real) vector vector =
        if not hasNonZeroOffDiag then
          Vector.tabulate (nBrown, fn i => Vector.fromList [(i, 1.0)])
        else
          let
            val fNames = Vector.tabulate (nBrown, fn i => #1 (Vector.sub (brownianInfos, i)))
            val rawMat = LinAlg.tabulate (nBrown, nBrown, pairCorr)
            val subCm =
              (Market.correlationFromMatrix (fNames, rawMat))
              handle Money.FinanceError _ =>
                Market.nearestCorrelationMatrix {maxIters = 200, tol = 1.0e~10} (fNames, rawMat)
            val lMat = Market.choleskyFactor subCm
          in
            Vector.tabulate (nBrown, fn i =>
              let
                fun collect (j, acc) =
                  if j > i then Vector.fromList (List.rev acc)
                  else
                    let val v = LinAlg.sub (lMat, i, j)
                    in
                      if Real.abs v > 1.0e~15 then collect (j + 1, (j, v) :: acc)
                      else collect (j + 1, acc)
                    end
              in
                collect (0, [])
              end)
          end

      (* Precompute per-factor CRN base keys (independent of factor ordering!). *)
      val brownCrnKeys = Vector.tabulate (nBrown, fn i =>
        crnFactorKey (seed, #1 (Vector.sub (brownianInfos, i)), 0w0))
      val hwIntCrnKeys = Vector.tabulate (nCcy, fn ci =>
        crnFactorKey (seed, #1 (Vector.sub (brownianInfos, irOff + ci)), 0w1))
      val hestonVarCrnKeys = Vector.tabulate (nEq, fn ei =>
        crnFactorKey (seed, "EQVAR:" ^ #ticker (Vector.sub (eqDataVec, ei)), 0w0))

      (* Precompute rate-FX and equity-FX correlations for quanto adjustments. *)
      val rateFxCorr = Vector.tabulate (nCcy, fn ci =>
        if ci = 0 then 0.0 else pairCorr (irOff + ci, fxOff + ci - 1))

      (* 5. Allocate output arrays for each simulated factor. *)
      val totalCells = numSteps * numPaths
      val ccyArrays = Vector.tabulate (nCcy, fn ci =>
        let
          val xArr : real Array.array = Array.array (totalCells, 0.0)
          val mArr : real Array.array = Array.array (totalCells, 1.0)
          val fxOpt : real Array.array option =
            if ci = 0 then NONE
            else SOME (Array.array (totalCells, #2 (Vector.sub (fxMetaVec, ci - 1))))
        in
          (xArr, mArr, fxOpt)
        end)

      (* Equity setup: model, optional vol surface, discount curve, discrete dividends, initial S*. *)
      val horizonDate = Vector.sub (dates, numSteps - 1)
      val eqSetupVec = Vector.tabulate (nEq, fn ei =>
        let
          val eq = Vector.sub (eqDataVec, ei)
          val tkr = #ticker eq
          val ccy = #currency eq
          val ccyIdx =
            case avlFind (Money.compareCurrency, ccyMap, ccy) of
              SOME idx => idx
            | NONE => fail (whereName, "internal error: missing equity currency")
          val dyn = lookupEqModel (model, tkr)
          val eqDisc = Market.yieldCurve (market, #discountCurveId eq)
          val eqVolOpt : VolSurface.t option =
            case dyn of
              HestonQe _ => tryOpt (fn () => Market.volSurface (market, #volSurfaceId eq))
            | _ => SOME (Market.volSurface (market, #volSurfaceId eq))
          (* Filter discrete dividends in (asOf, horizonDate]. *)
          val activeDivs =
            List.filter (fn {exDate, cashAmount} =>
              cashAmount > 0.0
              andalso CivilDate.compare (exDate, asOf) = GREATER
              andalso CivilDate.compare (exDate, horizonDate) <> GREATER) (#discreteDividends eq)
          val pvAllDivs0 =
            List.foldl (fn ({exDate, cashAmount}, acc) =>
              acc + cashAmount * YieldCurve.discount (eqDisc, exDate)) 0.0 activeDivs
          val useEscrow = not (List.null activeDivs) andalso (#spot eq - pvAllDivs0 > 1.0e~6 * #spot eq)
          val sClean0 = if useEscrow then #spot eq - pvAllDivs0 else #spot eq
          (* Precompute remaining escrowed dividend PV at each step (deterministic ratio over P(0, t_k)). *)
          val divPvGrid = Vector.tabulate (numSteps, fn k =>
            if not useEscrow then 0.0
            else
              let
                val dk = Vector.sub (dates, k)
                val pk = YieldCurve.discount (eqDisc, dk)
              in
                List.foldl (fn ({exDate, cashAmount}, acc) =>
                  if CivilDate.compare (exDate, dk) = GREATER then
                    acc + cashAmount * (YieldCurve.discount (eqDisc, exDate) / pk)
                  else acc) 0.0 activeDivs
              end)
          val eqDiscP0 = Vector.tabulate (numSteps, fn k => YieldCurve.discount (eqDisc, Vector.sub (dates, k)))
          val eqFwdGrid = Vector.tabulate (numSteps, fn k =>
            if k = 0 andalso CivilDate.compare (Vector.sub (dates, 0), asOf) = EQUAL then #spot eq
            else Market.equityForward (market, tkr, Vector.sub (dates, k)))
          val rhoEqFx =
            if ccyIdx = 0 then 0.0
            else pairCorr (eqOff + ei, fxOff + ccyIdx - 1)
          val spotArr : real Array.array = Array.array (totalCells, #spot eq)
          val varArrOpt : real Array.array option =
            case dyn of
              HestonQe {v0, ...} => SOME (Array.array (totalCells, v0))
            | _ => NONE
        in
          {
            eq = eq,
            ccyIdx = ccyIdx,
            dyn = dyn,
            eqVolOpt = eqVolOpt,
            activeDivs = activeDivs,
            useEscrow = useEscrow,
            sClean0 = sClean0,
            divPvGrid = divPvGrid,
            eqDiscP0 = eqDiscP0,
            eqFwdGrid = eqFwdGrid,
            rhoEqFx = rhoEqFx,
            spotArr = spotArr,
            varArrOpt = varArrOpt
          }
        end)

      (* Live per-path state arrays updated across steps (eliminates extra lookups and stores clean S* & R_fx). *)
      val curX = Vector.tabulate (nCcy, fn _ => Array.array (numPaths, 0.0))
      val curLnM = Vector.tabulate (nCcy, fn _ => Array.array (numPaths, 0.0))
      val curLnR = Vector.tabulate (nFx, fn fi => Array.array (numPaths, Math.ln (#2 (Vector.sub (fxMetaVec, fi)))))
      val curLnS = Vector.tabulate (nEq, fn ei => Array.array (numPaths, Math.ln (#sClean0 (Vector.sub (eqSetupVec, ei)))))
      val curVar = Vector.tabulate (nEq, fn ei =>
        case #dyn (Vector.sub (eqSetupVec, ei)) of
          HestonQe {v0, ...} => Array.array (numPaths, v0)
        | _ => Array.array (0, 0.0))
      val crAcc : real Array.array = Array.array (nCr * numPaths, 0.0)

      (* Tiny reusable per-step scratch buffers (zero allocation inside path loop!). *)
      val zBuf : real Array.array = Array.array (nBrown, 0.0)
      val dwBuf : real Array.array = Array.array (nBrown, 0.0)
      val hwIntBuf : real Array.array = Array.array (nCcy, 0.0)
      val hestVarBuf : real Array.array = Array.array (nEq, 0.0)
      val dLnMCurPos : real Array.array = Array.array (nCcy, 0.0)
      val dLnMCurNeg : real Array.array = Array.array (nCcy, 0.0)

      val nBasePaths = if antithetic then (numPaths + 1) div 2 else numPaths

      (* Helper to compute FX step variance dw and vol sigma_X over [tPrev, tNext]. *)
      fun fxStepVariance (fi : int, tPrev : real, tNext : real, dPrev : CivilDate.t, dNext : CivilDate.t) : real * real =
        let
          val dt = tNext - tPrev
        in
          if dt <= 0.0 then (0.0, 0.0)
          else
            let
              val (c, _, volOpt) = Vector.sub (fxMetaVec, fi)
            in
              case volOpt of
                NONE => (0.01 * dt, 0.10)
              | SOME (surf, isInv) =>
                  let
                    val (bCcy, qCcy) = if isInv then (pivotCcy, c) else (c, pivotCcy)
                    val fPrev = if tPrev <= 1.0e~9 then 1.0 else Market.fxForward (market, bCcy, qCcy, dPrev)
                    val fNext = Market.fxForward (market, bCcy, qCcy, dNext)
                    val w0 =
                      if tPrev <= 1.0e~9 then 0.0
                      else VolSurface.totalVariance surf {expiry = tPrev, forward = fPrev, strike = fPrev}
                    val w1 = VolSurface.totalVariance surf {expiry = tNext, forward = fNext, strike = fNext}
                    val dw =
                      if w1 > w0 then w1 - w0
                      else
                        let val v = VolSurface.impliedVolBlack surf {expiry = tNext, forward = fNext, strike = fNext}
                        in v * v * dt end
                  in
                    (dw, Math.sqrt (dw / dt))
                  end
            end
        end

      (* Advance all factors over one time interval [tPrev, tNext] and write step k into cube arrays. *)
      fun runStep (k : int, dPrev : CivilDate.t, dNext : CivilDate.t, tPrev : real, tNext : real) : unit =
        let
          val dt = tNext - tPrev
          val sqrtDt = Math.sqrt (Real.max (0.0, dt))
          val stepOff = k * numPaths
        in
          if dt <= 0.0 then
            (* Initial anchor step t = 0: copy deterministic initial states directly. *)
            let
              fun initCcy ci =
                if ci >= nCcy then ()
                else
                  let
                    val (xArr, mArr, fxOpt) = Vector.sub (ccyArrays, ci)
                    fun fillP p =
                      if p >= numPaths then ()
                      else
                        (Array.update (xArr, stepOff + p, 0.0);
                         Array.update (mArr, stepOff + p, 1.0);
                         (case fxOpt of
                            SOME fxA => Array.update (fxA, stepOff + p, #2 (Vector.sub (fxMetaVec, ci - 1)))
                          | NONE => ());
                         fillP (p + 1))
                  in
                    fillP 0;
                    initCcy (ci + 1)
                  end
              fun initEq ei =
                if ei >= nEq then ()
                else
                  let
                    val st = Vector.sub (eqSetupVec, ei)
                    val s0 = #spot (#eq st)
                    val spotArr = #spotArr st
                    val varOpt = #varArrOpt st
                    val v0 =
                      case #dyn st of
                        HestonQe {v0 = vInit, ...} => vInit
                      | _ => 0.0
                    fun fillP p =
                      if p >= numPaths then ()
                      else
                        (Array.update (spotArr, stepOff + p, s0);
                         (case varOpt of
                            SOME vA => Array.update (vA, stepOff + p, v0)
                          | NONE => ());
                         fillP (p + 1))
                  in
                    fillP 0;
                    initEq (ei + 1)
                  end
            in
              initCcy 0;
              initEq 0
            end
          else
            let
              (* Precompute step CRN keys. *)
              val brownStepKeys = Vector.tabulate (nBrown, fn i => crnStepKey (Vector.sub (brownCrnKeys, i), k))
              val hwIntStepKeys = Vector.tabulate (nCcy, fn ci => crnStepKey (Vector.sub (hwIntCrnKeys, ci), k))
              val hestStepKeys = Vector.tabulate (nEq, fn ei => crnStepKey (Vector.sub (hestonVarCrnKeys, ei), k))

              (* Precompute FX step variances & vols. *)
              val fxStepData = Vector.tabulate (nFx, fn fi =>
                let
                  val (dw, sigX) = fxStepVariance (fi, tPrev, tNext, dPrev, dNext)
                in
                  (dw, Math.sqrt (Real.max (0.0, dw)), sigX)
                end)

              (* Precompute HW1F exact transition constants per currency. *)
              val hwStepData = Vector.tabulate (nCcy, fn ci =>
                let
                  val (_, hw as {meanReversion = a, sigma}, disc, p0Grid, vrGrid) = Vector.sub (ccyVecMeta, ci)
                  val e = Math.exp (~a * dt)
                  val bDt = hw1fB (a, dt)
                  val cDt = hw1fC (a, dt)
                  val varX = hw1fVarX (hw, dt)
                  val sdX = Math.sqrt varX
                  val varI = hw1fVr (hw, dt)
                  val covXI = 0.5 * sigma * sigma * bDt * bDt
                  val (betaXI, condSdI) =
                    if varX <= 1.0e~30 then (0.0, 0.0)
                    else
                      let
                        val beta = covXI / varX
                        val cVar = Real.max (0.0, varI - covXI * beta)
                      in
                        (beta, Math.sqrt cVar)
                      end
                  val pPrev = if k = 0 then 1.0 else Vector.sub (p0Grid, k - 1)
                  val pNext = Vector.sub (p0Grid, k)
                  val vrPrev = if k = 0 then 0.0 else Vector.sub (vrGrid, k - 1)
                  val vrNext = Vector.sub (vrGrid, k)
                  (* Foreign-rate quanto drift under Q^pivot: q_r = -rho_{r_c, X_c} * sigma_r * sigma_X *)
                  val qRate =
                    if ci = 0 then 0.0
                    else
                      let val (_, _, sigX) = Vector.sub (fxStepData, ci - 1)
                      in ~(Vector.sub (rateFxCorr, ci) * sigma * sigX) end
                  val xQuantoShift = qRate * bDt
                  val iQuantoShift = qRate * cDt
                  val detLnMStep = Math.ln (pPrev / pNext) + 0.5 * (vrNext - vrPrev) + iQuantoShift
                in
                  {
                    e = e,
                    bDt = bDt,
                    sdX = sdX,
                    betaXI = betaXI,
                    condSdI = condSdI,
                    xQuantoShift = xQuantoShift,
                    detLnMStep = detLnMStep
                  }
                end)

              (* Precompute Equity step constants. *)
              val eqStepData = Vector.tabulate (nEq, fn ei =>
                let
                  val st = Vector.sub (eqSetupVec, ei)
                  val eq = #eq st
                  val ccyIdx = #ccyIdx st
                  val (_, _, _, p0CcyGrid, _) = Vector.sub (ccyVecMeta, ccyIdx)
                  val pCcyPrev = if k = 0 then 1.0 else Vector.sub (p0CcyGrid, k - 1)
                  val pCcyNext = Vector.sub (p0CcyGrid, k)
                  val eqDiscP0 = #eqDiscP0 st
                  val pEqPrev = if k = 0 then 1.0 else Vector.sub (eqDiscP0, k - 1)
                  val pEqNext = Vector.sub (eqDiscP0, k)
                  val basisAdj = Math.ln ((pEqPrev / pEqNext) / (pCcyPrev / pCcyNext))
                  val sigFx =
                    if ccyIdx = 0 then 0.0
                    else #3 (Vector.sub (fxStepData, ccyIdx - 1))
                  val fPrev = if k = 0 then #spot eq else Vector.sub (#eqFwdGrid st, k - 1)
                  val fNext = Vector.sub (#eqFwdGrid st, k)
                  val fMid = Math.sqrt (Real.max (1.0e~12, fPrev * fNext))
                  val tMid = Real.max (1.0e~3, 0.5 * (tPrev + tNext))
                  val divDrop =
                    if #useEscrow st then 0.0
                    else
                      List.foldl (fn ({exDate, cashAmount}, acc) =>
                        if CivilDate.compare (exDate, dPrev) = GREATER
                           andalso CivilDate.compare (exDate, dNext) <> GREATER
                        then acc + cashAmount else acc) 0.0 (#activeDivs st)
                  val divPvNext = Vector.sub (#divPvGrid st, k)
                  val (dwGbm, sqrtDwGbm, sigGbm) =
                    case (#dyn st, #eqVolOpt st) of
                      (LognormalGbm, SOME surf) =>
                        let
                          val w0 =
                            if tPrev <= 1.0e~9 then 0.0
                            else VolSurface.totalVariance surf {expiry = tPrev, forward = fPrev, strike = fPrev}
                          val w1 = VolSurface.totalVariance surf {expiry = tNext, forward = fNext, strike = fNext}
                          val dw =
                            if w1 > w0 then w1 - w0
                            else
                              let val v = VolSurface.impliedVolBlack surf {expiry = tNext, forward = fNext, strike = fNext}
                              in v * v * dt end
                        in
                          (dw, Math.sqrt (Real.max (0.0, dw)), Math.sqrt (Real.max (0.0, dw / dt)))
                        end
                    | (DupireLocalVol, SOME surf) =>
                        let
                          val v = VolSurface.impliedVolBlack surf {expiry = tNext, forward = fNext, strike = fNext}
                        in
                          (v * v * dt, v * sqrtDt, v)
                        end
                    | _ => (0.0, 0.0, 0.0)
                  val quantoGbm =
                    if ccyIdx = 0 then 0.0
                    else ~(#rhoEqFx st * sigGbm * sigFx * dt)
                  val hestPre =
                    case #dyn st of
                      HestonQe {kappa, theta, xi, rhoSpotVar = rho, ...} =>
                        let
                          val eK = Math.exp (~kappa * dt)
                          val oneMinusE =
                            if kappa * dt < 1.0e~4 then
                              let val z = kappa * dt
                              in z * (1.0 - z * (0.5 - z * (1.0 / 6.0 - z / 24.0))) end
                            else 1.0 - eK
                          val c1 = xi * xi * eK * oneMinusE / kappa
                          val c2 = 0.5 * theta * xi * xi * oneMinusE * oneMinusE / kappa
                          val (k0Raw, k1, k2, k3, k4, aMart) =
                            if xi <= 1.0e~14 then (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
                            else
                              let
                                val g1 = 0.5
                                val g2 = 0.5
                                val krx = kappa * rho / xi - 0.5
                                val rx = rho / xi
                                val kk0 = ~(rho * kappa * theta * dt / xi)
                                val kk1 = g1 * dt * krx - rx
                                val kk2 = g2 * dt * krx + rx
                                val kk3 = g1 * dt * (1.0 - rho * rho)
                                val kk4 = g2 * dt * (1.0 - rho * rho)
                              in
                                (kk0, kk1, kk2, kk3, kk4, kk2 + 0.5 * kk4)
                              end
                        in
                          SOME {
                            eK = eK, theta = theta, xi = xi, rho = rho,
                            c1 = c1, c2 = c2,
                            k0Raw = k0Raw, k1 = k1, k2 = k2, k3 = k3, k4 = k4, aMart = aMart
                          }
                        end
                    | _ => NONE
                in
                  {
                    basisAdj = basisAdj,
                    sigFx = sigFx,
                    fMid = fMid,
                    tMid = tMid,
                    divDrop = divDrop,
                    divPvNext = divPvNext,
                    dwGbm = dwGbm,
                    sqrtDwGbm = sqrtDwGbm,
                    sigGbm = sigGbm,
                    quantoGbm = quantoGbm,
                    hestPre = hestPre
                  }
                end)

              (* Advance a single path p with sign sgn (+1.0 for primary, ~1.0 for antithetic). *)
              fun advanceOnePath (p : int, sgn : real, dLnMArr : real Array.array) : unit =
                let
                  val idxOut = stepOff + p
                  (* 1. HW1F short rates & numeraires *)
                  fun stepCcys ci =
                    if ci >= nCcy then ()
                    else
                      let
                        val hd = Vector.sub (hwStepData, ci)
                        val xCurArr = Vector.sub (curX, ci)
                        val lnMCurArr = Vector.sub (curLnM, ci)
                        val xOld = Array.sub (xCurArr, p)
                        val lnMOld = Array.sub (lnMCurArr, p)
                        val zX = sgn * Array.sub (dwBuf, irOff + ci)
                        val zInt = sgn * Array.sub (hwIntBuf, ci)
                        val shockX = #sdX hd * zX
                        val xNew = #e hd * xOld + #xQuantoShift hd + shockX
                        val iStep = #bDt hd * xOld + #betaXI hd * shockX + #condSdI hd * zInt
                        val dLnM = #detLnMStep hd + iStep
                        val lnMNew = lnMOld + dLnM
                        val mNew = Math.exp lnMNew
                        val (xOut, mOut, _) = Vector.sub (ccyArrays, ci)
                      in
                        Array.update (xCurArr, p, xNew);
                        Array.update (lnMCurArr, p, lnMNew);
                        Array.update (dLnMArr, ci, dLnM);
                        Array.update (xOut, idxOut, xNew);
                        Array.update (mOut, idxOut, mNew);
                        stepCcys (ci + 1)
                      end
                  val () = stepCcys 0
                  val lnMPivot = Array.sub (Vector.sub (curLnM, 0), p)

                  (* 2. FX rates via exact martingale R_c = X_c * M_c / M_pivot *)
                  fun stepFxs fi =
                    if fi >= nFx then ()
                    else
                      let
                        val (dw, sqrtDw, _) = Vector.sub (fxStepData, fi)
                        val lnRArr = Vector.sub (curLnR, fi)
                        val zFx = sgn * Array.sub (dwBuf, fxOff + fi)
                        val lnRNew = Array.sub (lnRArr, p) - 0.5 * dw + sqrtDw * zFx
                        val lnMC = Array.sub (Vector.sub (curLnM, fi + 1), p)
                        val xFx = Math.exp (lnRNew + lnMPivot - lnMC)
                        val (_, _, fxOpt) = Vector.sub (ccyArrays, fi + 1)
                      in
                        Array.update (lnRArr, p, lnRNew);
                        (case fxOpt of
                           SOME fxOut => Array.update (fxOut, idxOut, xFx)
                         | NONE => ());
                        stepFxs (fi + 1)
                      end
                  val () = stepFxs 0

                  (* 3. Equities (GBM / Dupire Local Vol / Andersen QE-M Heston) *)
                  fun stepEqs ei =
                    if ei >= nEq then ()
                    else
                      let
                        val st = Vector.sub (eqSetupVec, ei)
                        val ed = Vector.sub (eqStepData, ei)
                        val eq = #eq st
                        val ccyIdx = #ccyIdx st
                        val dLnME = Array.sub (dLnMArr, ccyIdx) + #basisAdj ed
                        val qDt = #dividendYield eq * dt
                        val lnSArr = Vector.sub (curLnS, ei)
                        val lnSOld = Array.sub (lnSArr, p)
                        val zEq = sgn * Array.sub (dwBuf, eqOff + ei)
                        val lnSNew0 =
                          case #dyn st of
                            LognormalGbm =>
                              lnSOld + dLnME - qDt + #quantoGbm ed - 0.5 * #dwGbm ed + #sqrtDwGbm ed * zEq
                          | DupireLocalVol =>
                              let
                                val sCurr = Real.max (1.0e~8, Math.exp lnSOld)
                                val sigLocRaw =
                                  case #eqVolOpt st of
                                    SOME surf =>
                                      (VolSurface.localVolDupire surf {
                                         expiry = #tMid ed, forward = #fMid ed, strike = sCurr
                                       }
                                       handle Money.FinanceError _ => #sigGbm ed)
                                  | NONE => #sigGbm ed
                                val sigLoc = clamp (sigLocRaw, 0.01, 3.0)
                                val dw = sigLoc * sigLoc * dt
                                val qAdj =
                                  if ccyIdx = 0 then 0.0
                                  else ~(#rhoEqFx st * sigLoc * #sigFx ed * dt)
                              in
                                lnSOld + dLnME - qDt + qAdj - 0.5 * dw + sigLoc * sqrtDt * zEq
                              end
                          | HestonQe _ =>
                              let
                                val hp =
                                  case #hestPre ed of
                                    SOME h => h
                                  | NONE => fail (whereName, "internal error: missing Heston precomputation")
                                val vArr = Vector.sub (curVar, ei)
                                val vOld = Array.sub (vArr, p)
                                val zV = sgn * Array.sub (hestVarBuf, ei)
                                val m = #theta hp + (vOld - #theta hp) * #eK hp
                                val (vNew, lnStep) =
                                  if #xi hp <= 1.0e~14 then
                                    let
                                      val vn = Real.max (0.0, m)
                                      val vBar = 0.5 * (vOld + vn)
                                      val dw = Real.max (0.0, vBar * dt)
                                      val qAdj =
                                        if ccyIdx = 0 then 0.0
                                        else ~(#rhoEqFx st * Math.sqrt (Real.max (0.0, vBar)) * #sigFx ed * dt)
                                    in
                                      (vn, qAdj - 0.5 * dw + Math.sqrt dw * zEq)
                                    end
                                  else if m <= 1.0e~15 then
                                    (0.0, 0.0)
                                  else
                                    let
                                      val s2 = Real.max (0.0, vOld * #c1 hp + #c2 hp)
                                      val psi = s2 / (m * m)
                                      val aM = #aMart hp
                                      val (vn, k0Star) =
                                        if psi <= 1.5 then
                                          let
                                            val invPsi2 = 2.0 / psi
                                            val b2 = Real.max (0.0, invPsi2 - 1.0 + Math.sqrt (invPsi2 * Real.max (0.0, invPsi2 - 1.0)))
                                            val bVal = Math.sqrt b2
                                            val aQe = m / (1.0 + b2)
                                            val vSample = aQe * (bVal + zV) * (bVal + zV)
                                            val den = 1.0 - 2.0 * aM * aQe
                                            val k0 =
                                              if den > 0.01 then
                                                ~(aM * aQe * b2 / den) + 0.5 * Math.ln den
                                                - (#k1 hp + 0.5 * #k3 hp) * vOld
                                              else #k0Raw hp
                                          in
                                            (vSample, k0)
                                          end
                                        else
                                          let
                                            val pQe = (psi - 1.0) / (psi + 1.0)
                                            val oneMinusP = 2.0 / (psi + 1.0)
                                            val betaQe = oneMinusP / m
                                            val oneMinusU = Dist.sf stdNormal zV
                                            val vSample =
                                              if oneMinusU >= oneMinusP then 0.0
                                              else ~(Math.ln (Real.max (1.0e~300, oneMinusU / oneMinusP))) / betaQe
                                            val k0 =
                                              if aM < 0.99 * betaQe then
                                                let
                                                  val mgf = pQe + betaQe * oneMinusP / (betaQe - aM)
                                                in
                                                  if mgf > 1.0e~15 then
                                                    ~(Math.ln mgf) - (#k1 hp + 0.5 * #k3 hp) * vOld
                                                  else #k0Raw hp
                                                end
                                              else #k0Raw hp
                                          in
                                            (vSample, k0)
                                          end
                                      val varPerp = Real.max (0.0, #k3 hp * vOld + #k4 hp * vn)
                                      val qAdj =
                                        if ccyIdx = 0 then 0.0
                                        else ~(#rhoEqFx st * Math.sqrt (Real.max (0.0, 0.5 * (vOld + vn))) * #sigFx ed * dt)
                                    in
                                      (vn, k0Star + #k1 hp * vOld + #k2 hp * vn + Math.sqrt varPerp * zEq + qAdj)
                                    end
                              in
                                Array.update (vArr, p, vNew);
                                (case #varArrOpt st of
                                   SOME vOut => Array.update (vOut, idxOut, vNew)
                                 | NONE => ());
                                lnSOld + dLnME - qDt + lnStep
                              end
                        val sCleanNew =
                          if #divDrop ed > 0.0 then
                            Real.max (1.0e~8 * #spot eq, Math.exp lnSNew0 - #divDrop ed)
                          else Math.exp lnSNew0
                        val lnSFinal = if #divDrop ed > 0.0 then Math.ln sCleanNew else lnSNew0
                        val sReported = sCleanNew + #divPvNext ed
                      in
                        Array.update (lnSArr, p, lnSFinal);
                        Array.update (#spotArr st, idxOut, sReported);
                        stepEqs (ei + 1)
                      end
                  val () = stepEqs 0

                  (* 4. Credit Brownian accumulator *)
                  fun stepCrs cri =
                    if cri >= nCr then ()
                    else
                      let
                        val idx = cri * numPaths + p
                        val zCr = sgn * Array.sub (dwBuf, crOff + cri)
                      in
                        Array.update (crAcc, idx, Array.sub (crAcc, idx) + sqrtDt * zCr);
                        stepCrs (cri + 1)
                      end
                in
                  stepCrs 0
                end

              (* Inner loop over base paths b = 0 .. nBasePaths - 1 *)
              fun loopPaths b =
                if b >= nBasePaths then ()
                else
                  let
                    (* Draw independent CRN standard normals for each Brownian factor. *)
                    fun fillZ i =
                      if i >= nBrown then ()
                      else
                        (Array.update (zBuf, i, wordToNormal (crnDrawWord (Vector.sub (brownStepKeys, i), b)));
                         fillZ (i + 1))
                    val () = fillZ 0

                    (* Correlate via sparse Cholesky L * Z. *)
                    fun fillDw i =
                      if i >= nBrown then ()
                      else
                        let
                          val row = Vector.sub (sparseChol, i)
                          val rLen = Vector.length row
                          fun dot (m, acc) =
                            if m >= rLen then acc
                            else
                              let val (j, lij) = Vector.sub (row, m)
                              in dot (m + 1, acc + lij * Array.sub (zBuf, j)) end
                        in
                          Array.update (dwBuf, i, dot (0, 0.0));
                          fillDw (i + 1)
                        end
                    val () = fillDw 0

                    (* Draw independent HW1F integral residuals and Heston variance normals. *)
                    fun fillHwInt ci =
                      if ci >= nCcy then ()
                      else
                        let
                          val hd = Vector.sub (hwStepData, ci)
                          val v =
                            if #condSdI hd <= 0.0 then 0.0
                            else wordToNormal (crnDrawWord (Vector.sub (hwIntStepKeys, ci), b))
                        in
                          Array.update (hwIntBuf, ci, v);
                          fillHwInt (ci + 1)
                        end
                    val () = fillHwInt 0

                    fun fillHest ei =
                      if ei >= nEq then ()
                      else
                        let
                          val v =
                            case #dyn (Vector.sub (eqSetupVec, ei)) of
                              HestonQe _ => wordToNormal (crnDrawWord (Vector.sub (hestStepKeys, ei), b))
                            | _ => 0.0
                        in
                          Array.update (hestVarBuf, ei, v);
                          fillHest (ei + 1)
                        end
                    val () = fillHest 0

                    val pPos = if antithetic then 2 * b else b
                    val () = advanceOnePath (pPos, 1.0, dLnMCurPos)
                    val () =
                      if antithetic andalso pPos + 1 < numPaths then
                        advanceOnePath (pPos + 1, ~1.0, dLnMCurNeg)
                      else ()
                  in
                    loopPaths (b + 1)
                  end
            in
              loopPaths 0
            end
        end

      (* Execute all steps k = 0 .. numSteps - 1. *)
      fun walkSteps k =
        if k >= numSteps then ()
        else
          let
            val dPrev = if k = 0 then asOf else Vector.sub (dates, k - 1)
            val dNext = Vector.sub (dates, k)
            val tPrev = if k = 0 then 0.0 else Vector.sub (times, k - 1)
            val tNext = Vector.sub (times, k)
          in
            runStep (k, dPrev, dNext, tPrev, tNext);
            walkSteps (k + 1)
          end
      val () = walkSteps 0

      (* 6. Finalize Cox / Gaussian-copula credit default thresholds targetH[p]. *)
      val totalT = Vector.sub (times, numSteps - 1)
      val crVec = Vector.tabulate (nCr, fn cri =>
        let
          val cc = Vector.sub (crCurveVec, cri)
          val cumHGrid = Vector.tabulate (numSteps, fn k =>
            let val s = CreditCurve.survival (cc, Vector.sub (dates, k))
            in if s <= 0.0 then Real.posInf else Real.max (0.0, ~(Math.ln s)) end)
          val tH : real Array.array = Array.array (numPaths, 1.0)
          val () =
            if totalT > 0.0 then
              let
                val invSqrtT = 1.0 / Math.sqrt totalT
                fun fillP p =
                  if p >= numPaths then ()
                  else
                    let val z = Array.sub (crAcc, cri * numPaths + p) * invSqrtT
                    in
                      Array.update (tH, p, expTargetFromNormal z);
                      fillP (p + 1)
                    end
              in
                fillP 0
              end
            else
              (* Degenerate single-date grid at asOf: draw correlated single-step normals at step 0. *)
              let
                val crKeys = Vector.tabulate (nBrown, fn i => crnStepKey (Vector.sub (brownCrnKeys, i), 0))
                val row = Vector.sub (sparseChol, crOff + cri)
                val rLen = Vector.length row
                fun fillBase b =
                  if b >= nBasePaths then ()
                  else
                    let
                      fun dot (m, acc) =
                        if m >= rLen then acc
                        else
                          let
                            val (j, lij) = Vector.sub (row, m)
                            val zj = wordToNormal (crnDrawWord (Vector.sub (crKeys, j), b))
                          in
                            dot (m + 1, acc + lij * zj)
                          end
                      val z = dot (0, 0.0)
                      val pPos = if antithetic then 2 * b else b
                      val () = Array.update (tH, pPos, expTargetFromNormal z)
                      val () =
                        if antithetic andalso pPos + 1 < numPaths then
                          Array.update (tH, pPos + 1, expTargetFromNormal (~z))
                        else ()
                    in
                      fillBase (b + 1)
                    end
              in
                fillBase 0
              end
        in
          {
            entityId = CreditCurve.entityId cc,
            curve = cc,
            cumHazardGrid = cumHGrid,
            targetH = tH
          }
        end)

      val ccyVec = Vector.tabulate (nCcy, fn ci =>
        let
          val (c, hw, disc, p0Grid, vrGrid) = Vector.sub (ccyVecMeta, ci)
          val (xArr, mArr, fxOpt) = Vector.sub (ccyArrays, ci)
        in
          {
            ccy = c,
            hw = hw,
            discCurve = disc,
            p0Grid = p0Grid,
            vrGrid = vrGrid,
            xState = xArr,
            numeraire = mArr,
            fxToPivot = fxOpt
          }
        end)

      val eqVec = Vector.tabulate (nEq, fn ei =>
        let
          val st = Vector.sub (eqSetupVec, ei)
          val eq = #eq st
        in
          {
            ticker = #ticker eq,
            currency = #currency eq,
            spot0 = #spot eq,
            spots = #spotArr st,
            vars = #varArrOpt st
          }
        end)
    in
      {
        asOf = asOf,
        dates = dates,
        times = times,
        numPaths = numPaths,
        antithetic = antithetic,
        pivotCcy = pivotCcy,
        pivotIdx = 0,
        ccyVec = ccyVec,
        ccyMap = ccyMap,
        eqVec = eqVec,
        eqMap = eqMap,
        crVec = crVec,
        crMap = crMap
      }
    end

  (* ---- Scenario Cube Accessors ---- *)

  fun cubeDates (cube : scenario_cube) : CivilDate.t vector = #dates cube

  fun cubePaths (cube : scenario_cube) : int = #numPaths cube

  fun checkStepPath (whereName : string, cube : scenario_cube, stepIdx : int, pathIdx : int) : unit =
    if stepIdx < 0 orelse stepIdx >= Vector.length (#dates cube) then
      fail (whereName, "stepIdx out of bounds")
    else if pathIdx < 0 orelse pathIdx >= #numPaths cube then
      fail (whereName, "pathIdx out of bounds")
    else ()

  fun lookupCcyCube (whereName : string, cube : scenario_cube, ccy : Money.currency) : ccy_cube =
    case avlFind (Money.compareCurrency, #ccyMap cube, ccy) of
      SOME idx => Vector.sub (#ccyVec cube, idx)
    | NONE => fail (whereName, "currency not simulated in scenario_cube: " ^ Money.currencyCode ccy)

  fun hw1fBondPrice (cube : scenario_cube) ({currency, stepIdx, pathIdx, maturity} : {
        currency : Money.currency,
        stepIdx : int,
        pathIdx : int,
        maturity : CivilDate.t
      }) : real =
    let
      val whereName = "hw1fBondPrice"
      val () = checkStepPath (whereName, cube, stepIdx, pathIdx)
      val ce = lookupCcyCube (whereName, cube, currency)
      val dStep = Vector.sub (#dates cube, stepIdx)
    in
      if CivilDate.compare (maturity, dStep) <> GREATER then 1.0
      else
        let
          val t = Vector.sub (#times cube, stepIdx)
          val bigT = act365Frac (#asOf cube, maturity)
          val tau = bigT - t
          val p0t = Vector.sub (#p0Grid ce, stepIdx)
          val p0T = YieldCurve.discount (#discCurve ce, maturity)
          val hw = #hw ce
          val vrT = hw1fVr (hw, bigT)
          val vrt = Vector.sub (#vrGrid ce, stepIdx)
          val vrTau = hw1fVr (hw, tau)
          val bTau = hw1fB (#meanReversion hw, tau)
          val x = Array.sub (#xState ce, stepIdx * #numPaths cube + pathIdx)
          val res = (p0T / p0t) * Math.exp (0.5 * (vrTau - vrT + vrt) - bTau * x)
        in
          if Real.isFinite res andalso res > 0.0 then res
          else fail (whereName, "non-finite or non-positive bond price")
        end
    end

  fun fxToPivotAt (whereName : string, cube : scenario_cube, ccy : Money.currency, stepIdx : int, pathIdx : int) : real =
    if ccy = #pivotCcy cube then 1.0
    else
      let
        val ce = lookupCcyCube (whereName, cube, ccy)
      in
        case #fxToPivot ce of
          NONE => 1.0
        | SOME fxArr => Array.sub (fxArr, stepIdx * #numPaths cube + pathIdx)
      end

  fun fxSpotAt (cube : scenario_cube) ({base, quote, stepIdx, pathIdx} : {
        base : Money.currency,
        quote : Money.currency,
        stepIdx : int,
        pathIdx : int
      }) : real =
    let
      val whereName = "fxSpotAt"
      val () = checkStepPath (whereName, cube, stepIdx, pathIdx)
    in
      if base = quote then 1.0
      else
        let
          val b = fxToPivotAt (whereName, cube, base, stepIdx, pathIdx)
          val q = fxToPivotAt (whereName, cube, quote, stepIdx, pathIdx)
        in
          b / q
        end
    end

  fun equitySpotAt (cube : scenario_cube) ({ticker, stepIdx, pathIdx} : {
        ticker : string,
        stepIdx : int,
        pathIdx : int
      }) : real =
    let
      val whereName = "equitySpotAt"
      val () = checkStepPath (whereName, cube, stepIdx, pathIdx)
    in
      case avlFind (String.compare, #eqMap cube, ticker) of
        SOME idx => Array.sub (#spots (Vector.sub (#eqVec cube, idx)), stepIdx * #numPaths cube + pathIdx)
      | NONE => fail (whereName, "equity not simulated in scenario_cube: " ^ ticker)
    end

  fun numeraireAt (cube : scenario_cube) ({currency, stepIdx, pathIdx} : {
        currency : Money.currency,
        stepIdx : int,
        pathIdx : int
      }) : real =
    let
      val whereName = "numeraireAt"
      val () = checkStepPath (whereName, cube, stepIdx, pathIdx)
      val ce = lookupCcyCube (whereName, cube, currency)
    in
      Array.sub (#numeraire ce, stepIdx * #numPaths cube + pathIdx)
    end

  fun defaultedByAt (cube : scenario_cube) ({entityId, stepIdx, pathIdx} : {
        entityId : string,
        stepIdx : int,
        pathIdx : int
      }) : bool =
    let
      val whereName = "defaultedByAt"
      val () = checkStepPath (whereName, cube, stepIdx, pathIdx)
    in
      case avlFind (String.compare, #crMap cube, entityId) of
        SOME idx =>
          let val cr = Vector.sub (#crVec cube, idx)
          in Array.sub (#targetH cr, pathIdx) <= Vector.sub (#cumHazardGrid cr, stepIdx) end
      | NONE => fail (whereName, "credit entity not simulated in scenario_cube: " ^ entityId)
    end

  (* ---- Longstaff-Schwartz (LSM) Orthogonal Hermite Polynomial QR Regression ---- *)

  (* Normalized probabilists' Hermite polynomials He_j(u) / sqrt(j!) for j = 1..6. *)
  fun hermiteScaled (deg : int, u : real) : real =
    case deg of
      1 => u
    | 2 => (u * u - 1.0) * 0.7071067811865475
    | 3 => (u * (u * u - 3.0)) * 0.4082482904638630
    | 4 =>
        let val u2 = u * u
        in (u2 * (u2 - 6.0) + 3.0) * 0.2041241452319315 end
    | 5 =>
        let val u2 = u * u
        in (u * (u2 * (u2 - 10.0) + 15.0)) * 0.09128709291752768 end
    | 6 =>
        let val u2 = u * u
        in (u2 * (u2 * (u2 - 15.0) + 45.0) - 15.0) * 0.03726779962499649 end
    | _ => 1.0

  (* Fit conditional expectation E[y | F_{t_k}] on subset `fitIdxs` (length mFit)
     and evaluate predictions for every path in `evalIdxs` (length mEval),
     writing predictions into `outPred` at indices `evalIdxs[r]`. *)
  fun lsmRegressPredict (
      cube : scenario_cube,
      stepIdx : int,
      degree : int,
      fitIdxs : int Array.array,
      mFit : int,
      yAll : real Array.array,
      evalIdxs : int Array.array,
      mEval : int,
      outPred : real Array.array
    ) : unit =
    if mFit <= 0 orelse mEval <= 0 then ()
    else
      let
        val numPaths = #numPaths cube
        val stepOff = stepIdx * numPaths

        (* Sample mean over fitIdxs as fallback / degree-0 estimate. *)
        fun sumY (r, acc) =
          if r >= mFit then acc
          else sumY (r + 1, acc + Array.sub (yAll, Array.sub (fitIdxs, r)))
        val meanY = sumY (0, 0.0) / Real.fromInt mFit

        fun fillConst v =
          let
            fun go r =
              if r >= mEval then ()
              else (Array.update (outPred, Array.sub (evalIdxs, r), v); go (r + 1))
          in
            go 0
          end
      in
        if degree <= 0 orelse mFit < 6 then
          fillConst meanY
        else
          let
            (* Gather candidate continuous state-variable reader functions at stepIdx. *)
            val eqReaders =
              List.tabulate (Vector.length (#eqVec cube), fn ei =>
                let
                  val eq = Vector.sub (#eqVec cube, ei)
                  val invS0 = 1.0 / #spot0 eq
                  val spots = #spots eq
                in
                  fn p => Array.sub (spots, stepOff + p) * invS0
                end)
            val fxReaders =
              let
                val nC = Vector.length (#ccyVec cube)
                fun collect (ci, acc) =
                  if ci >= nC then List.rev acc
                  else
                    let val ce = Vector.sub (#ccyVec cube, ci)
                    in
                      case #fxToPivot ce of
                        NONE => collect (ci + 1, acc)
                      | SOME fxA =>
                          let val inv0 = 1.0 / Real.max (1.0e~12, Array.sub (fxA, 0))
                          in collect (ci + 1, (fn p => Array.sub (fxA, stepOff + p) * inv0) :: acc) end
                    end
              in
                collect (0, [])
              end
            val irReaders =
              let
                val nC = Vector.length (#ccyVec cube)
                fun collect (ci, acc) =
                  if ci >= nC then List.rev acc
                  else
                    let val ce = Vector.sub (#ccyVec cube, ci)
                    in
                      if #sigma (#hw ce) > 1.0e~12 then
                        let val xA = #xState ce
                        in collect (ci + 1, (fn p => Array.sub (xA, stepOff + p)) :: acc) end
                      else collect (ci + 1, acc)
                    end
              in
                collect (0, [])
              end
            val varReaders =
              let
                val nE = Vector.length (#eqVec cube)
                fun collect (ei, acc) =
                  if ei >= nE then List.rev acc
                  else
                    case #vars (Vector.sub (#eqVec cube, ei)) of
                      NONE => collect (ei + 1, acc)
                    | SOME vA => collect (ei + 1, (fn p => Array.sub (vA, stepOff + p)) :: acc)
              in
                collect (0, [])
              end

            val allCont = eqReaders @ fxReaders @ irReaders @ varReaders

            (* Standardize each continuous state variable over fitIdxs; drop constant variables. *)
            val activeCont : ((int -> real) * real * real) list =
              List.foldr (fn (rd, acc) =>
                let
                  fun sumFn (r, s) =
                    if r >= mFit then s else sumFn (r + 1, s + rd (Array.sub (fitIdxs, r)))
                  val mu = sumFn (0, 0.0) / Real.fromInt mFit
                  fun varFn (r, s) =
                    if r >= mFit then s
                    else
                      let val d = rd (Array.sub (fitIdxs, r)) - mu
                      in varFn (r + 1, s + d * d) end
                  val sd = Math.sqrt (varFn (0, 0.0) / Real.fromInt mFit)
                in
                  if Real.isFinite sd andalso sd > 1.0e~12 then (rd, mu, 1.0 / sd) :: acc
                  else acc
                end) [] allCont

            (* Credit survival indicators (linear only, when non-constant on fitIdxs). *)
            val activeCr : (int -> real) list =
              let
                val nCr = Vector.length (#crVec cube)
                fun collect (cri, acc) =
                  if cri >= nCr then List.rev acc
                  else
                    let
                      val cr = Vector.sub (#crVec cube, cri)
                      val hStep = Vector.sub (#cumHazardGrid cr, stepIdx)
                      val tH = #targetH cr
                      fun rd p = if Array.sub (tH, p) <= hStep then 0.0 else 1.0
                      fun countAlive (r, c) =
                        if r >= mFit then c
                        else if Array.sub (tH, Array.sub (fitIdxs, r)) > hStep then countAlive (r + 1, c + 1)
                        else countAlive (r + 1, c)
                      val aliveCnt = countAlive (0, 0)
                    in
                      if aliveCnt > 0 andalso aliveCnt < mFit then collect (cri + 1, rd :: acc)
                      else collect (cri + 1, acc)
                    end
              in
                collect (0, [])
              end

            (* Build basis function vector capped at min(maxLsmCols, mFit div 4). *)
            val colCap = Int.min (maxLsmCols, Int.max (1, mFit div 4))
            val contVec = Vector.fromList activeCont
            val nCont = Vector.length contVec
            val basisFnsList : (int -> real) list =
              let
                fun addPow (d, cols, cnt) =
                  if d > degree orelse cnt >= colCap then (cols, cnt)
                  else
                    let
                      fun addVars (vi, cs, c) =
                        if vi >= nCont orelse c >= colCap then (cs, c)
                        else
                          let
                            val (rd, mu, invSd) = Vector.sub (contVec, vi)
                            val f = fn p => hermiteScaled (d, clamp ((rd p - mu) * invSd, ~6.0, 6.0))
                          in
                            addVars (vi + 1, f :: cs, c + 1)
                          end
                      val (cs1, c1) = addVars (0, cols, cnt)
                    in
                      addPow (d + 1, cs1, c1)
                    end
                val (cols1, cnt1) = addPow (1, [fn _ => 1.0], 1)
                (* Add pairwise cross-terms u_i * u_j when degree >= 2 and <= 6 continuous factors. *)
                val (cols2, cnt2) =
                  if degree >= 2 andalso nCont >= 2 andalso nCont <= 6 andalso cnt1 < colCap then
                    let
                      fun pairs (i, j, cs, c) =
                        if i >= nCont orelse c >= colCap then (cs, c)
                        else if j >= nCont then pairs (i + 1, i + 2, cs, c)
                        else
                          let
                            val (ri, mui, isi) = Vector.sub (contVec, i)
                            val (rj, muj, isj) = Vector.sub (contVec, j)
                            val f = fn p =>
                              clamp ((ri p - mui) * isi, ~6.0, 6.0) * clamp ((rj p - muj) * isj, ~6.0, 6.0)
                          in
                            pairs (i, j + 1, f :: cs, c + 1)
                          end
                    in
                      pairs (0, 1, cols1, cnt1)
                    end
                  else (cols1, cnt1)
                val (cols3, _) =
                  List.foldl (fn (rd, (cs, c)) =>
                    if c >= colCap then (cs, c) else (rd :: cs, c + 1)) (cols2, cnt2) activeCr
              in
                List.rev cols3
              end
            val basisVec = Vector.fromList basisFnsList
            val nCols = Vector.length basisVec
          in
            if nCols <= 1 then fillConst meanY
            else
              let
                val aMat = LinAlg.tabulate (mFit, nCols, fn (r, j) =>
                  Vector.sub (basisVec, j) (Array.sub (fitIdxs, r)))
                val bVec = Vector.tabulate (mFit, fn r => Array.sub (yAll, Array.sub (fitIdxs, r)))
                fun solveCoeffs () : real vector option =
                  SOME (#coeffs (LinAlg.leastSquaresQr (aMat, bVec)))
                  handle LinAlg.SingularMatrix _ =>
                    (* Ridge-augmented QR fallback for collinear state variables. *)
                    let
                      val lam = 1.0e~6
                      val aAug = LinAlg.tabulate (mFit + nCols, nCols, fn (r, j) =>
                        if r < mFit then LinAlg.sub (aMat, r, j)
                        else if r - mFit = j then (if j = 0 then 1.0e~10 else lam)
                        else 0.0)
                      val bAug = Vector.tabulate (mFit + nCols, fn r =>
                        if r < mFit then Vector.sub (bVec, r) else 0.0)
                    in
                      (SOME (#coeffs (LinAlg.leastSquaresQr (aAug, bAug))))
                      handle LinAlg.SingularMatrix _ => NONE
                           | LinAlg.DimensionMismatch _ => NONE
                    end
                  | LinAlg.DimensionMismatch _ => NONE
              in
                case solveCoeffs () of
                  NONE => fillConst meanY
                | SOME coeffs =>
                    let
                      fun evalOne r =
                        if r >= mEval then ()
                        else
                          let
                            val p = Array.sub (evalIdxs, r)
                            fun dot (j, acc) =
                              if j >= nCols then acc
                              else dot (j + 1, acc + Vector.sub (coeffs, j) * Vector.sub (basisVec, j) p)
                            val pred = dot (0, 0.0)
                            val safePred = if Real.isFinite pred then pred else meanY
                          in
                            Array.update (outPred, p, safePred);
                            evalOne (r + 1)
                          end
                    in
                      evalOne 0
                    end
              end
          end
      end

  (* ---- Contract Evaluation Engine (Observables, Conditions, Deflated Cashflows & LSM) ---- *)

  fun findStepFloor (dates : CivilDate.t vector, d : CivilDate.t) : int =
    let
      val n = Vector.length dates
      fun bsearch (lo, hi) =
        if lo >= hi then lo
        else
          let
            val mid = lo + (hi - lo + 1) div 2
          in
            if CivilDate.compare (Vector.sub (dates, mid), d) <> GREATER then bsearch (mid, hi)
            else bsearch (lo, mid - 1)
          end
    in
      if CivilDate.compare (d, Vector.sub (dates, 0)) = LESS then 0
      else if CivilDate.compare (d, Vector.sub (dates, n - 1)) <> LESS then n - 1
      else bsearch (0, n - 1)
    end

  fun findStepNearest (dates : CivilDate.t vector, d : CivilDate.t) : int =
    let
      val n = Vector.length dates
      val lo = findStepFloor (dates, d)
    in
      if lo + 1 >= n then lo
      else
        let
          val dLo = Vector.sub (dates, lo)
          val dHi = Vector.sub (dates, lo + 1)
          val distLo = Int.abs (CivilDate.diffDays (dLo, d))
          val distHi = Int.abs (CivilDate.diffDays (d, dHi))
        in
          if distHi < distLo then lo + 1 else lo
        end
    end

  fun tryParseFxPair (s : string) : (Money.currency * Money.currency) option =
    if String.size s = 7 andalso String.sub (s, 3) = #"/" then
      let
        val bStr = String.substring (s, 0, 3)
        val qStr = String.substring (s, 4, 3)
      in
        SOME (Money.currencyFromCode bStr, Money.currencyFromCode qStr)
        handle Money.FinanceError _ => NONE
      end
    else NONE

  fun tenorDaysForIndex (indexId : string) : int =
    if containsUpperSubstr (indexId, "12M") orelse containsUpperSubstr (indexId, "1Y") then 365
    else if containsUpperSubstr (indexId, "6M") then 182
    else if containsUpperSubstr (indexId, "3M") then 91
    else if containsUpperSubstr (indexId, "1M") then 30
    else 1

  (* Sparse per-step deflated pivot cashflow schedule: cf[k] = SOME arr(numPaths) or NONE (all zeros). *)
  type cf_schedule = real Array.array option Array.array

  fun emptySchedule (numSteps : int) : cf_schedule =
    let
      val arr : real Array.array option Array.array = Array.array (numSteps, NONE)
    in
      arr
    end

  fun ensureStepArr (sched : cf_schedule, k : int, numPaths : int) : real Array.array =
    case Array.sub (sched, k) of
      SOME a => a
    | NONE =>
        let val a : real Array.array = Array.array (numPaths, 0.0)
        in Array.update (sched, k, SOME a); a end

  fun addSchedulesInto (dst : cf_schedule, src : cf_schedule, numSteps : int, numPaths : int, scaleSign : real) : unit =
    let
      fun goK k =
        if k >= numSteps then ()
        else
          (case Array.sub (src, k) of
             NONE => goK (k + 1)
           | SOME sA =>
               let
                 val dA = ensureStepArr (dst, k, numPaths)
                 fun goP p =
                   if p >= numPaths then ()
                   else (Array.update (dA, p, Array.sub (dA, p) + scaleSign * Array.sub (sA, p)); goP (p + 1))
               in
                 goP 0;
                 goK (k + 1)
               end)
    in
      goK 0
    end

  fun sumScheduleFrom (sched : cf_schedule, kStart : int, numSteps : int, numPaths : int) : real Array.array =
    let
      val out : real Array.array = Array.array (numPaths, 0.0)
      fun goK k =
        if k >= numSteps then ()
        else
          (case Array.sub (sched, k) of
             NONE => goK (k + 1)
           | SOME sA =>
               let
                 fun goP p =
                   if p >= numPaths then ()
                   else (Array.update (out, p, Array.sub (out, p) + Array.sub (sA, p)); goP (p + 1))
               in
                 goP 0;
                 goK (k + 1)
               end)
    in
      goK kStart;
      out
    end

  fun hasCashflowAfter (sched : cf_schedule, k : int, numSteps : int) : bool =
    let
      fun go j =
        if j >= numSteps then false
        else
          case Array.sub (sched, j) of
            SOME _ => true
          | NONE => go (j + 1)
    in
      go (k + 1)
    end

  fun evaluateContractToSchedule (
      whereName : string,
      cube : scenario_cube,
      market : Market.t,
      fixings : Market.fixings,
      lsmDegree : int,
      contract : Contract.t
    ) : cf_schedule =
    let
      val () = Contract.validate contract
      val dates = #dates cube
      val asOf = #asOf cube
      val numSteps = Vector.length dates
      val numPaths = #numPaths cube
      val lastDate = Vector.sub (dates, numSteps - 1)
      val pivotNum = #numeraire (Vector.sub (#ccyVec cube, 0))
      val allIdxs : int Array.array = Array.tabulate (numPaths, fn p => p)

      (* Cache yield curves looked up during contract evaluation. *)
      val ycCache : (string, YieldCurve.t * Money.currency * YieldCurve.t) avl ref = ref AvlEmpty
      fun getCurveInfo (curveId : string) : YieldCurve.t * Money.currency * YieldCurve.t =
        case avlFind (String.compare, !ycCache, curveId) of
          SOME info => info
        | NONE =>
            let
              val yc = Market.yieldCurve (market, curveId)
              val ccy = YieldCurve.currency yc
              val ce = lookupCcyCube (whereName, cube, ccy)
              val info = (yc, ccy, #discCurve ce)
            in
              ycCache := avlInsert (String.compare, !ycCache, curveId, info);
              info
            end

      fun projBondPrice (curveId : string, k : int, p : int, maturity : CivilDate.t) : real =
        let
          val dStep = Vector.sub (dates, k)
        in
          if CivilDate.compare (maturity, dStep) <> GREATER then 1.0
          else
            let
              val (yc, ccy, baseDisc) = getCurveInfo curveId
              val pHw = hw1fBondPrice cube {currency = ccy, stepIdx = k, pathIdx = p, maturity = maturity}
            in
              if YieldCurve.id yc = YieldCurve.id baseDisc then pHw
              else
                let
                  val fYc = YieldCurve.discount (yc, maturity) / YieldCurve.discount (yc, dStep)
                  val fBase = YieldCurve.discount (baseDisc, maturity) / YieldCurve.discount (baseDisc, dStep)
                in
                  pHw * (fYc / fBase)
                end
            end
        end

      fun evalObs (ob : Contract.obs, k : int, p : int) : real =
        let
          val dk = Vector.sub (dates, k)
        in
          case ob of
            Contract.Const x => x
          | Contract.DaysSince d0 => Real.fromInt (CivilDate.diffDays (d0, dk))
          | Contract.EquitySpotObs ticker => equitySpotAt cube {ticker = ticker, stepIdx = k, pathIdx = p}
          | Contract.FxRateObs (b, q) => fxSpotAt cube {base = b, quote = q, stepIdx = k, pathIdx = p}
          | Contract.DiscountFactorObs {curveId, maturity} => projBondPrice (curveId, k, p, maturity)
          | Contract.ForwardRateObs {curveId, dayCount, startDate, endDate} =>
              if CivilDate.compare (endDate, startDate) <> GREATER then
                if endDate = startDate then 0.0
                else fail (whereName, "ForwardRateObs endDate precedes startDate")
              else
                let
                  val tau =
                    (BusinessCalendar.yearFraction dayCount (startDate, endDate))
                    handle CivilDate.CalendarError msg => fail (whereName, msg)
                in
                  if tau <= 0.0 then 0.0
                  else if CivilDate.compare (startDate, asOf) = LESS then
                    (case Market.lookupFixing (fixings, curveId, startDate) of
                       SOME v => v
                     | NONE =>
                         let
                           val (yc, _, _) = getCurveInfo curveId
                           val sEff = CivilDate.max (startDate, asOf)
                           val eEff = CivilDate.max (endDate, sEff)
                         in
                           if eEff = sEff then YieldCurve.instForwardAtTime (yc, 0.0)
                           else YieldCurve.forwardRate (yc, dayCount, sEff, eEff)
                         end)
                  else
                    let
                      val kEval =
                        if CivilDate.compare (startDate, dk) = LESS then findStepFloor (dates, startDate)
                        else k
                      val p1 = projBondPrice (curveId, kEval, p, startDate)
                      val p2 = projBondPrice (curveId, kEval, p, endDate)
                    in
                      (p1 / p2 - 1.0) / tau
                    end
                end
          | Contract.FixingObs {indexId, date} =>
              (case Market.lookupFixing (fixings, indexId, date) of
                 SOME v => v
               | NONE =>
                   if CivilDate.compare (date, asOf) = LESS then
                     fail (whereName, "missing historical fixing for " ^ indexId)
                   else
                     let val kFix = findStepNearest (dates, date)
                     in
                       case avlFind (String.compare, #eqMap cube, indexId) of
                         SOME idx => Array.sub (#spots (Vector.sub (#eqVec cube, idx)), kFix * numPaths + p)
                       | NONE =>
                           (case tryParseFxPair indexId of
                              SOME (b, q) => fxSpotAt cube {base = b, quote = q, stepIdx = kFix, pathIdx = p}
                            | NONE =>
                                (case tryOpt (fn () => Market.yieldCurve (market, indexId)) of
                                   SOME _ =>
                                     let
                                       val dFix = Vector.sub (dates, kFix)
                                       val tDays = tenorDaysForIndex indexId
                                       val dEnd =
                                         (CivilDate.addDays (dFix, tDays))
                                         handle CivilDate.CalendarError msg => fail (whereName, msg)
                                       val p1 = projBondPrice (indexId, kFix, p, dFix)
                                       val p2 = projBondPrice (indexId, kFix, p, dEnd)
                                       val tau = Real.fromInt tDays / 365.0
                                     in
                                       (p1 / p2 - 1.0) / tau
                                     end
                                 | NONE => fail (whereName, "cannot resolve FixingObs indexId: " ^ indexId)))
                     end)
          | Contract.SurvivalObs entityId =>
              (case Market.lookupDefault (fixings, entityId) of
                 SOME {defaultDate, ...} =>
                   if CivilDate.compare (defaultDate, dk) <> GREATER then 0.0 else 1.0
               | NONE =>
                   if defaultedByAt cube {entityId = entityId, stepIdx = k, pathIdx = p} then 0.0 else 1.0)
          | Contract.RunningMaxObs {underlying, dates = obsDates} =>
              evalRunning (underlying, obsDates, k, p, 0)
          | Contract.RunningMinObs {underlying, dates = obsDates} =>
              evalRunning (underlying, obsDates, k, p, 1)
          | Contract.RunningAvgObs {underlying, dates = obsDates} =>
              evalRunning (underlying, obsDates, k, p, 2)
          | Contract.NegObs a => ~(evalObs (a, k, p))
          | Contract.AbsObs a => Real.abs (evalObs (a, k, p))
          | Contract.ExpObs a => Math.exp (evalObs (a, k, p))
          | Contract.LogObs a =>
              let val v = evalObs (a, k, p)
              in if v > 0.0 then Math.ln v else fail (whereName, "LogObs domain error (<= 0)") end
          | Contract.SqrtObs a =>
              let val v = evalObs (a, k, p)
              in if v >= 0.0 then Math.sqrt v else fail (whereName, "SqrtObs domain error (< 0)") end
          | Contract.AddObs (a, b) => evalObs (a, k, p) + evalObs (b, k, p)
          | Contract.SubObs (a, b) => evalObs (a, k, p) - evalObs (b, k, p)
          | Contract.MulObs (a, b) => evalObs (a, k, p) * evalObs (b, k, p)
          | Contract.DivObs (a, b) =>
              let
                val num = evalObs (a, k, p)
                val den = evalObs (b, k, p)
              in
                if Real.== (den, 0.0) then fail (whereName, "DivObs division by zero")
                else num / den
              end
          | Contract.MaxObs (a, b) => Real.max (evalObs (a, k, p), evalObs (b, k, p))
          | Contract.MinObs (a, b) => Real.min (evalObs (a, k, p), evalObs (b, k, p))
          | Contract.CondObs (cond, a, b) =>
              if evalCond (cond, k, p) then evalObs (a, k, p) else evalObs (b, k, p)
        end

      and evalObsPast (ob : Contract.obs, dPast : CivilDate.t, p : int) : real =
        case ob of
          Contract.Const x => x
        | Contract.DaysSince d0 => Real.fromInt (CivilDate.diffDays (d0, dPast))
        | Contract.EquitySpotObs ticker => Market.requireFixing (fixings, ticker, dPast)
        | Contract.FxRateObs (b, q) =>
            if b = q then 1.0
            else Market.requireFixing (fixings, Money.currencyCode b ^ "/" ^ Money.currencyCode q, dPast)
        | Contract.FixingObs {indexId, date} => Market.requireFixing (fixings, indexId, date)
        | Contract.NegObs a => ~(evalObsPast (a, dPast, p))
        | Contract.AbsObs a => Real.abs (evalObsPast (a, dPast, p))
        | Contract.ExpObs a => Math.exp (evalObsPast (a, dPast, p))
        | Contract.LogObs a =>
            let val v = evalObsPast (a, dPast, p)
            in if v > 0.0 then Math.ln v else fail (whereName, "LogObs domain error (<= 0)") end
        | Contract.SqrtObs a =>
            let val v = evalObsPast (a, dPast, p)
            in if v >= 0.0 then Math.sqrt v else fail (whereName, "SqrtObs domain error (< 0)") end
        | Contract.AddObs (a, b) => evalObsPast (a, dPast, p) + evalObsPast (b, dPast, p)
        | Contract.SubObs (a, b) => evalObsPast (a, dPast, p) - evalObsPast (b, dPast, p)
        | Contract.MulObs (a, b) => evalObsPast (a, dPast, p) * evalObsPast (b, dPast, p)
        | Contract.DivObs (a, b) =>
            let
              val num = evalObsPast (a, dPast, p)
              val den = evalObsPast (b, dPast, p)
            in
              if Real.== (den, 0.0) then fail (whereName, "DivObs division by zero")
              else num / den
            end
        | Contract.MaxObs (a, b) => Real.max (evalObsPast (a, dPast, p), evalObsPast (b, dPast, p))
        | Contract.MinObs (a, b) => Real.min (evalObsPast (a, dPast, p), evalObsPast (b, dPast, p))
        | _ => evalObs (ob, 0, p)

      and evalRunning (underlying : Contract.obs, obsDates : CivilDate.t vector, k : int, p : int, mode : int) : real =
        let
          val dk = Vector.sub (dates, k)
          val n = Vector.length obsDates
          fun go (i, cnt, acc) =
            if i >= n then (cnt, acc)
            else
              let
                val d = Vector.sub (obsDates, i)
              in
                if CivilDate.compare (d, dk) = GREATER then go (i + 1, cnt, acc)
                else
                  let
                    val v =
                      if CivilDate.compare (d, asOf) = LESS then evalObsPast (underlying, d, p)
                      else evalObs (underlying, findStepNearest (dates, d), p)
                    val acc' =
                      if cnt = 0 then v
                      else if mode = 0 then Real.max (acc, v)
                      else if mode = 1 then Real.min (acc, v)
                      else acc + v
                  in
                    go (i + 1, cnt + 1, acc')
                  end
              end
          val (cnt, acc) = go (0, 0, 0.0)
        in
          if cnt = 0 then evalObs (underlying, k, p)
          else if mode = 2 then acc / Real.fromInt cnt
          else acc
        end

      and evalCond (cond : Contract.cond, k : int, p : int) : bool =
        case cond of
          Contract.TrueCond => true
        | Contract.FalseCond => false
        | Contract.NotCond q => not (evalCond (q, k, p))
        | Contract.AndCond (a, b) => evalCond (a, k, p) andalso evalCond (b, k, p)
        | Contract.OrCond (a, b) => evalCond (a, k, p) orelse evalCond (b, k, p)
        | Contract.DefaultedBy {entityId, byDate} =>
            (case Market.lookupDefault (fixings, entityId) of
               SOME {defaultDate, ...} => CivilDate.compare (defaultDate, byDate) <> GREATER
             | NONE =>
                 if CivilDate.compare (byDate, asOf) = LESS then false
                 else
                   case avlFind (String.compare, #crMap cube, entityId) of
                     SOME idx =>
                       let
                         val cr = Vector.sub (#crVec cube, idx)
                         val s = CreditCurve.survival (#curve cr, byDate)
                         val h = if s <= 0.0 then Real.posInf else Real.max (0.0, ~(Math.ln s))
                       in
                         Array.sub (#targetH cr, p) <= h
                       end
                   | NONE => fail (whereName, "credit entity not simulated in scenario_cube: " ^ entityId))
        | Contract.LtObs (a, b) => evalObs (a, k, p) < evalObs (b, k, p)
        | Contract.LeObs (a, b) => evalObs (a, k, p) <= evalObs (b, k, p)
        | Contract.GtObs (a, b) => evalObs (a, k, p) > evalObs (b, k, p)
        | Contract.GeObs (a, b) => evalObs (a, k, p) >= evalObs (b, k, p)

      (* Evaluate contract acquired at step kAcq with per-path knock-out boundary koStep
         (alive on path p at step k iff k < koStep[p]) and optional beyond-horizon maturity date. *)
      fun evalContract (c : Contract.t, kAcq : int, koStep : int Array.array option, beyondMat : CivilDate.t option) : cf_schedule =
        let
          fun isAlive (k, p) =
            case koStep of
              NONE => true
            | SOME ko => k < Array.sub (ko, p)
        in
          case c of
            Contract.Zero => emptySchedule numSteps
          | Contract.One ccy =>
              let
                val sched = emptySchedule numSteps
                val arr = ensureStepArr (sched, kAcq, numPaths)
                val stepOff = kAcq * numPaths
                fun go p =
                  if p >= numPaths then ()
                  else
                    (if isAlive (kAcq, p) then
                       let
                         val fx = fxToPivotAt (whereName, cube, ccy, kAcq, p)
                         val mP = Array.sub (pivotNum, stepOff + p)
                         val dfExtra =
                           case beyondMat of
                             NONE => 1.0
                           | SOME dMat =>
                               hw1fBondPrice cube {
                                 currency = ccy,
                                 stepIdx = kAcq,
                                 pathIdx = p,
                                 maturity = dMat
                               }
                       in
                         Array.update (arr, p, fx * dfExtra / mP)
                       end
                     else ();
                     go (p + 1))
              in
                go 0;
                sched
              end
          | Contract.Give inner =>
              let
                val sched = evalContract (inner, kAcq, koStep, beyondMat)
                fun negK k =
                  if k >= numSteps then ()
                  else
                    (case Array.sub (sched, k) of
                       NONE => negK (k + 1)
                     | SOME a =>
                         let
                           fun negP p =
                             if p >= numPaths then ()
                             else (Array.update (a, p, ~(Array.sub (a, p))); negP (p + 1))
                         in
                           negP 0;
                           negK (k + 1)
                         end)
              in
                negK 0;
                sched
              end
          | Contract.And (c1, c2) =>
              let
                val s1 = evalContract (c1, kAcq, koStep, beyondMat)
                val s2 = evalContract (c2, kAcq, koStep, beyondMat)
              in
                addSchedulesInto (s1, s2, numSteps, numPaths, 1.0);
                s1
              end
          | Contract.When (Contract.AtDate d, inner) =>
              if CivilDate.compare (d, asOf) = LESS then emptySchedule numSteps
              else if CivilDate.compare (d, Vector.sub (dates, kAcq)) = LESS then emptySchedule numSteps
              else if CivilDate.compare (d, lastDate) = GREATER then
                evalContract (inner, numSteps - 1, koStep, SOME d)
              else
                let val kD = findStepNearest (dates, d)
                in evalContract (inner, Int.max (kAcq, kD), koStep, NONE) end
          | Contract.Scale (ob, inner) =>
              let
                val sInner = evalContract (inner, kAcq, koStep, beyondMat)
                val scales : real Array.array = Array.array (numPaths, 0.0)
                fun evalS p =
                  if p >= numPaths then ()
                  else
                    (if isAlive (kAcq, p) then
                       let val v = evalObs (ob, kAcq, p)
                       in
                         if Real.isFinite v then Array.update (scales, p, v)
                         else fail (whereName, "Scale observable evaluated to non-finite value")
                       end
                     else ();
                     evalS (p + 1))
                val () = evalS 0
                fun mulK k =
                  if k >= numSteps then ()
                  else
                    (case Array.sub (sInner, k) of
                       NONE => mulK (k + 1)
                     | SOME a =>
                         let
                           fun mulP p =
                             if p >= numPaths then ()
                             else (Array.update (a, p, Array.sub (a, p) * Array.sub (scales, p)); mulP (p + 1))
                         in
                           mulP 0;
                           mulK (k + 1)
                         end)
              in
                mulK 0;
                sInner
              end
          | Contract.Cond (cond, c1, c2) =>
              let
                val s1 = evalContract (c1, kAcq, koStep, beyondMat)
                val s2 = evalContract (c2, kAcq, koStep, beyondMat)
                val flags : bool Array.array = Array.array (numPaths, false)
                fun evalF p =
                  if p >= numPaths then ()
                  else
                    (if isAlive (kAcq, p) then Array.update (flags, p, evalCond (cond, kAcq, p))
                     else ();
                     evalF (p + 1))
                val () = evalF 0
                val out = emptySchedule numSteps
                fun mergeK k =
                  if k >= numSteps then ()
                  else
                    (case (Array.sub (s1, k), Array.sub (s2, k)) of
                       (NONE, NONE) => mergeK (k + 1)
                     | (a1Opt, a2Opt) =>
                         let
                           val dst = ensureStepArr (out, k, numPaths)
                           fun mergeP p =
                             if p >= numPaths then ()
                             else
                               let
                                 val v =
                                   if not (isAlive (kAcq, p)) then 0.0
                                   else if Array.sub (flags, p) then
                                     (case a1Opt of SOME a1 => Array.sub (a1, p) | NONE => 0.0)
                                   else
                                     (case a2Opt of SOME a2 => Array.sub (a2, p) | NONE => 0.0)
                               in
                                 Array.update (dst, p, v);
                                 mergeP (p + 1)
                               end
                         in
                           mergeP 0;
                           mergeK (k + 1)
                         end)
              in
                mergeK 0;
                out
              end
          | Contract.Or (c1, c2) =>
              let
                val s1 = evalContract (c1, kAcq, koStep, beyondMat)
                val s2 = evalContract (c2, kAcq, koStep, beyondMat)
                val y1 = sumScheduleFrom (s1, kAcq, numSteps, numPaths)
                val y2 = sumScheduleFrom (s2, kAcq, numSteps, numPaths)
                val stepOff = kAcq * numPaths
                val diffSpot : real Array.array = Array.tabulate (numPaths, fn p =>
                  (Array.sub (y1, p) - Array.sub (y2, p)) * Array.sub (pivotNum, stepOff + p))
                val choose1 : bool Array.array = Array.array (numPaths, false)
                val future1 = hasCashflowAfter (s1, kAcq, numSteps)
                val future2 = hasCashflowAfter (s2, kAcq, numSteps)
                val () =
                  if not future1 andalso not future2 then
                    let
                      fun go p =
                        if p >= numPaths then ()
                        else (Array.update (choose1, p, Array.sub (diffSpot, p) >= 0.0); go (p + 1))
                    in
                      go 0
                    end
                  else if kAcq = 0 then
                    let
                      fun sumD (p, acc) =
                        if p >= numPaths then acc else sumD (p + 1, acc + Array.sub (diffSpot, p))
                      val pick1 = sumD (0, 0.0) >= 0.0
                      fun go p =
                        if p >= numPaths then ()
                        else (Array.update (choose1, p, pick1); go (p + 1))
                    in
                      go 0
                    end
                  else
                    let
                      val predDiff : real Array.array = Array.array (numPaths, 0.0)
                      val () = lsmRegressPredict (cube, kAcq, lsmDegree, allIdxs, numPaths, diffSpot, allIdxs, numPaths, predDiff)
                      fun go p =
                        if p >= numPaths then ()
                        else (Array.update (choose1, p, Array.sub (predDiff, p) >= 0.0); go (p + 1))
                    in
                      go 0
                    end
                val out = emptySchedule numSteps
                fun mergeK k =
                  if k >= numSteps then ()
                  else
                    (case (Array.sub (s1, k), Array.sub (s2, k)) of
                       (NONE, NONE) => mergeK (k + 1)
                     | (a1Opt, a2Opt) =>
                         let
                           val dst = ensureStepArr (out, k, numPaths)
                           fun mergeP p =
                             if p >= numPaths then ()
                             else
                               let
                                 val v =
                                   if not (isAlive (kAcq, p)) then 0.0
                                   else if Array.sub (choose1, p) then
                                     (case a1Opt of SOME a1 => Array.sub (a1, p) | NONE => 0.0)
                                   else
                                     (case a2Opt of SOME a2 => Array.sub (a2, p) | NONE => 0.0)
                               in
                                 Array.update (dst, p, v);
                                 mergeP (p + 1)
                               end
                         in
                           mergeP 0;
                           mergeK (k + 1)
                         end)
              in
                mergeK 0;
                out
              end
          | Contract.Until (cond, inner) =>
              let
                val newKo : int Array.array = Array.array (numPaths, numSteps)
                fun scanPath p =
                  if p >= numPaths then ()
                  else
                    let
                      val outerLim =
                        case koStep of
                          NONE => numSteps
                        | SOME ko => Array.sub (ko, p)
                      fun scanK k =
                        if k >= outerLim then outerLim
                        else if evalCond (cond, k, p) then k
                        else scanK (k + 1)
                    in
                      Array.update (newKo, p, scanK kAcq);
                      scanPath (p + 1)
                    end
                val () = scanPath 0
              in
                evalContract (inner, kAcq, SOME newKo, beyondMat)
              end
          | Contract.Anytime {window, exerciseDates, inner} =>
              let
                val dAcq = Vector.sub (dates, kAcq)
                val rawSteps =
                  Vector.foldl (fn (d, acc) =>
                    if DateRange.contains (window, d)
                       andalso CivilDate.compare (d, dAcq) <> LESS
                       andalso CivilDate.compare (d, lastDate) <> GREATER
                    then Int.max (kAcq, findStepNearest (dates, d)) :: acc
                    else acc) [] exerciseDates
                val exSteps = Vector.fromList (sortAndDedup Int.compare rawSteps)
                val mEx = Vector.length exSteps
              in
                if mEx = 0 then emptySchedule numSteps
                else
                  let
                    (* Pre-evaluate exercise candidate schedule and immediate spot exercise values at each step. *)
                    val exCands = Vector.tabulate (mEx, fn i =>
                      let
                        val ki = Vector.sub (exSteps, i)
                        val schedI = evalContract (inner, ki, koStep, NONE)
                        val deflI = sumScheduleFrom (schedI, ki, numSteps, numPaths)
                        val stepOff = ki * numPaths
                        val spotI : real Array.array = Array.tabulate (numPaths, fn p =>
                          if isAlive (ki, p) then Array.sub (deflI, p) * Array.sub (pivotNum, stepOff + p)
                          else 0.0)
                        val estSpotI =
                          if hasCashflowAfter (schedI, ki, numSteps) andalso ki > 0 then
                            let
                              val pred : real Array.array = Array.array (numPaths, 0.0)
                              val () = lsmRegressPredict (cube, ki, lsmDegree, allIdxs, numPaths, spotI, allIdxs, numPaths, pred)
                            in
                              pred
                            end
                          else spotI
                      in
                        (ki, schedI, deflI, estSpotI)
                      end)

                    val bestExIdx : int Array.array = Array.array (numPaths, ~1)
                    val heldDefl : real Array.array = Array.array (numPaths, 0.0)
                    val itmIdxs : int Array.array = Array.array (numPaths, 0)
                    val yContSpot : real Array.array = Array.array (numPaths, 0.0)
                    val cHat : real Array.array = Array.array (numPaths, 0.0)

                    (* Initialize at final exercise step mEx - 1. *)
                    val () =
                      let
                        val (kLastEx, _, deflLast, estLast) = Vector.sub (exCands, mEx - 1)
                        fun go p =
                          if p >= numPaths then ()
                          else
                            (if isAlive (kLastEx, p) andalso Array.sub (estLast, p) > 0.0 then
                               (Array.update (bestExIdx, p, mEx - 1);
                                Array.update (heldDefl, p, Array.sub (deflLast, p)))
                             else ();
                             go (p + 1))
                      in
                        go 0
                      end

                    (* Longstaff-Schwartz backward induction for i = mEx - 2 down to 0. *)
                    fun backward i =
                      if i < 0 then ()
                      else
                        let
                          val (ki, _, deflI, estI) = Vector.sub (exCands, i)
                          val stepOff = ki * numPaths
                          fun fillCont p =
                            if p >= numPaths then ()
                            else
                              (Array.update (yContSpot, p, Array.sub (heldDefl, p) * Array.sub (pivotNum, stepOff + p));
                               fillCont (p + 1))
                          val () = fillCont 0
                        in
                          if ki = 0 then
                            let
                              fun sumAlive (p, sEx, sCont, cnt) =
                                if p >= numPaths then (sEx, sCont, cnt)
                                else if isAlive (0, p) then
                                  sumAlive (p + 1, sEx + Array.sub (estI, p), sCont + Array.sub (yContSpot, p), cnt + 1)
                                else sumAlive (p + 1, sEx, sCont, cnt)
                              val (sEx, sCont, cnt) = sumAlive (0, 0.0, 0.0, 0)
                              val () =
                                if cnt > 0 andalso sEx > sCont andalso sEx > 0.0 then
                                  let
                                    fun mark p =
                                      if p >= numPaths then ()
                                      else
                                        (if isAlive (0, p) then
                                           (Array.update (bestExIdx, p, 0);
                                            Array.update (heldDefl, p, Array.sub (deflI, p)))
                                         else ();
                                         mark (p + 1))
                                  in
                                    mark 0
                                  end
                                else ()
                            in
                              backward (i - 1)
                            end
                          else
                            let
                              fun collectItm (p, m) =
                                if p >= numPaths then m
                                else if isAlive (ki, p) andalso Array.sub (estI, p) > 0.0 then
                                  (Array.update (itmIdxs, m, p);
                                   collectItm (p + 1, m + 1))
                                else collectItm (p + 1, m)
                              val mItm = collectItm (0, 0)
                              val () =
                                if mItm > 0 then
                                  let
                                    val () = lsmRegressPredict (cube, ki, lsmDegree, itmIdxs, mItm, yContSpot, itmIdxs, mItm, cHat)
                                    fun decide r =
                                      if r >= mItm then ()
                                      else
                                        let
                                          val p = Array.sub (itmIdxs, r)
                                        in
                                          if Array.sub (estI, p) > Array.sub (cHat, p) then
                                            (Array.update (bestExIdx, p, i);
                                             Array.update (heldDefl, p, Array.sub (deflI, p)))
                                          else ();
                                          decide (r + 1)
                                        end
                                  in
                                    decide 0
                                  end
                                else ()
                            in
                              backward (i - 1)
                            end
                        end
                    val () = backward (mEx - 2)

                    (* Assemble realized deflated cashflow schedule from optimal exercise decisions. *)
                    val out = emptySchedule numSteps
                    fun assemble p =
                      if p >= numPaths then ()
                      else
                        let val chosen = Array.sub (bestExIdx, p)
                        in
                          if chosen >= 0 then
                            let
                              val (_, schedChosen, _, _) = Vector.sub (exCands, chosen)
                              fun copyK k =
                                if k >= numSteps then ()
                                else
                                  (case Array.sub (schedChosen, k) of
                                     NONE => copyK (k + 1)
                                   | SOME a =>
                                       let
                                         val v = Array.sub (a, p)
                                       in
                                         if not (Real.== (v, 0.0)) then
                                           let val dA = ensureStepArr (out, k, numPaths)
                                           in Array.update (dA, p, Array.sub (dA, p) + v) end
                                         else ();
                                         copyK (k + 1)
                                       end)
                            in
                              copyK 0;
                              assemble (p + 1)
                            end
                          else assemble (p + 1)
                        end
                    val () = assemble 0
                  in
                    out
                  end
              end
        end
    in
      evalContract (contract, 0, NONE, NONE)
    end

  (* ---- Public Exposure Matrix & Contract Pricing ---- *)

  fun exposurePathsContract ({cube, market, fixings, reportingCurrency, lsmDegree} : {
        cube : scenario_cube,
        market : Market.t,
        fixings : Market.fixings,
        reportingCurrency : Money.currency,
        lsmDegree : int
      }) (contract : Contract.t) : real vector vector =
    let
      val whereName = "exposurePathsContract"
      val () = validateLsmDegree (whereName, lsmDegree)
      val _ = lookupCcyCube (whereName, cube, reportingCurrency)
      val numSteps = Vector.length (#dates cube)
      val numPaths = #numPaths cube
      val pivotNum = #numeraire (Vector.sub (#ccyVec cube, 0))
      val pivotCcy = #pivotCcy cube
      val sched = evaluateContractToSchedule (whereName, cube, market, fixings, lsmDegree, contract)

      val allIdxs : int Array.array = Array.tabulate (numPaths, fn p => p)
      val futDefl : real Array.array = Array.array (numPaths, 0.0)
      val ySpot : real Array.array = Array.array (numPaths, 0.0)
      val predRow : real Array.array = Array.array (numPaths, 0.0)
      val rowsArr : real vector Array.array = Array.array (numSteps, Vector.fromList [])
      val hasAnyFuture = ref false

      fun addStepIntoFut k =
        case Array.sub (sched, k) of
          NONE => ()
        | SOME a =>
            let
              val () = hasAnyFuture := true
              fun go p =
                if p >= numPaths then ()
                else (Array.update (futDefl, p, Array.sub (futDefl, p) + Array.sub (a, p)); go (p + 1))
            in
              go 0
            end

      (* Walk backward from numSteps - 1 down to 0 computing clean MtM in reportingCurrency. *)
      fun walkBack k =
        if k < 0 then ()
        else if k = 0 then
          let
            val () = addStepIntoFut 0
            val fx0 = fxSpotAt cube {base = pivotCcy, quote = reportingCurrency, stepIdx = 0, pathIdx = 0}
            val m0 = Array.sub (pivotNum, 0)
            fun sum0 (p, acc) =
              if p >= numPaths then acc
              else sum0 (p + 1, acc + Array.sub (futDefl, p) * m0 * fx0)
            val mean0 = sum0 (0, 0.0) / Real.fromInt numPaths
            val v0 = Vector.tabulate (numPaths, fn _ => mean0)
          in
            Array.update (rowsArr, 0, v0)
          end
        else
          let
            val rowVec =
              if not (!hasAnyFuture) then
                Vector.tabulate (numPaths, fn _ => 0.0)
              else
                let
                  val stepOff = k * numPaths
                  fun fillY p =
                    if p >= numPaths then ()
                    else
                      let
                        val mK = Array.sub (pivotNum, stepOff + p)
                        val fxK = fxSpotAt cube {base = pivotCcy, quote = reportingCurrency, stepIdx = k, pathIdx = p}
                      in
                        Array.update (ySpot, p, Array.sub (futDefl, p) * mK * fxK);
                        fillY (p + 1)
                      end
                  val () = fillY 0
                  val () = lsmRegressPredict (cube, k, lsmDegree, allIdxs, numPaths, ySpot, allIdxs, numPaths, predRow)
                in
                  Vector.tabulate (numPaths, fn p => Array.sub (predRow, p))
                end
            val () = Array.update (rowsArr, k, rowVec)
            (* After recording clean ex-cashflow MtM at step k, accumulate step k cashflows for steps < k. *)
            val () = addStepIntoFut k
          in
            walkBack (k - 1)
          end
      val () = walkBack (numSteps - 1)
    in
      Array.vector rowsArr
    end

  (* Collect any extra market dependencies from FixingObs and equity dividend ex-dates. *)
  fun collectFixingDeps (market : Market.t, c : Contract.t) : Money.market_id list =
    let
      fun addIdx (idxId, acc) =
        case tryOpt (fn () => Market.equity (market, idxId)) of
          SOME _ => Money.EquitySpotId idxId :: acc
        | NONE =>
            (case tryParseFxPair idxId of
               SOME (b, q) => if b = q then acc else Money.FxSpotId (b, q) :: acc
             | NONE =>
                 (case tryOpt (fn () => Market.yieldCurve (market, idxId)) of
                    SOME _ => Money.YieldCurveId idxId :: acc
                  | NONE => acc))
      fun goObs (ob, acc) =
        case ob of
          Contract.FixingObs {indexId, ...} => addIdx (indexId, acc)
        | Contract.RunningMaxObs {underlying, ...} => goObs (underlying, acc)
        | Contract.RunningMinObs {underlying, ...} => goObs (underlying, acc)
        | Contract.RunningAvgObs {underlying, ...} => goObs (underlying, acc)
        | Contract.NegObs a => goObs (a, acc)
        | Contract.AbsObs a => goObs (a, acc)
        | Contract.ExpObs a => goObs (a, acc)
        | Contract.LogObs a => goObs (a, acc)
        | Contract.SqrtObs a => goObs (a, acc)
        | Contract.AddObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.SubObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.MulObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.DivObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.MaxObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.MinObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.CondObs (p, a, b) => goObs (b, goObs (a, goCond (p, acc)))
        | _ => acc
      and goCond (p, acc) =
        case p of
          Contract.NotCond q => goCond (q, acc)
        | Contract.AndCond (a, b) => goCond (b, goCond (a, acc))
        | Contract.OrCond (a, b) => goCond (b, goCond (a, acc))
        | Contract.LtObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.LeObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.GtObs (a, b) => goObs (b, goObs (a, acc))
        | Contract.GeObs (a, b) => goObs (b, goObs (a, acc))
        | _ => acc
      fun goC (ct, acc) =
        case ct of
          Contract.Zero => acc
        | Contract.One _ => acc
        | Contract.Give inner => goC (inner, acc)
        | Contract.Scale (ob, inner) => goC (inner, goObs (ob, acc))
        | Contract.And (a, b) => goC (b, goC (a, acc))
        | Contract.Or (a, b) => goC (b, goC (a, acc))
        | Contract.Cond (p, a, b) => goC (b, goC (a, goCond (p, acc)))
        | Contract.When (_, inner) => goC (inner, acc)
        | Contract.Anytime {inner, ...} => goC (inner, acc)
        | Contract.Until (p, inner) => goC (inner, goCond (p, acc))
    in
      goC (c, [])
    end

  fun priceContract (cfg : config) ({market, fixings, reportingCurrency, contract} : {
        market : Market.t,
        fixings : Market.fixings,
        reportingCurrency : Money.currency,
        contract : Contract.t
      }) : mc_estimate =
    let
      val whereName = "priceContract"
      val () = validateConfig (whereName, cfg)
      val () = Contract.validate contract
      val asOf = Market.asOf market

      (* Build complete dependency set covering contract, reportingCurrency, and FX pairs. *)
      val baseDeps = Contract.dependencies contract
      val fixingDeps = collectFixingDeps (market, contract)
      val allCcys = sortAndDedup Money.compareCurrency (reportingCurrency :: Contract.currencies contract)
      val extraIds =
        List.foldl (fn (ccy, acc) =>
          let
            val acc1 =
              case tryOpt (fn () => Market.discountCurveForCurrency (market, ccy)) of
                SOME yc => Money.YieldCurveId (YieldCurve.id yc) :: acc
              | NONE => acc
          in
            if ccy = reportingCurrency then acc1
            else Money.FxSpotId (ccy, reportingCurrency) :: acc1
          end) fixingDeps allCcys
      val deps = Money.unionIds (baseDeps, Money.idsFromList extraIds)

      (* Build or validate simulation date grid with upfront bomb guard. *)
      val dates =
        case #timeGrid cfg of
          SOME g => (validateDates (whereName, asOf, g); g)
        | NONE =>
            let
              val evDates = Contract.eventDates contract
              val horizonDate =
                case Contract.horizon contract of
                  NONE => asOf
                | SOME hd => CivilDate.max (asOf, hd)
              (* Include discrete dividend ex-dates for referenced equities within (asOf, horizonDate]. *)
              val divDates =
                List.foldl (fn (id, acc) =>
                  case id of
                    Money.EquitySpotId tkr =>
                      (case tryOpt (fn () => Market.equity (market, tkr)) of
                         SOME eq =>
                           List.foldl (fn ({exDate, cashAmount}, a) =>
                             if cashAmount > 0.0
                                andalso CivilDate.compare (exDate, asOf) = GREATER
                                andalso CivilDate.compare (exDate, horizonDate) <> GREATER
                             then exDate :: a else a) acc (#discreteDividends eq)
                       | NONE => acc)
                  | _ => acc) [] (Money.idsToList deps)
              val reqList = Vector.foldr op:: divDates evDates
              (* Fast O(1) cell-budget pre-check before building potentially huge time grid. *)
              val hDays = CivilDate.diffDays (asOf, horizonDate)
              val maxGapDays = Int.max (1, Real.floor (365.25 / Real.fromInt (#maxStepsPerYear cfg)))
              val estSteps = IntInf.+ (IntInf.fromInt 1, IntInf.div (IntInf.fromInt hDays, IntInf.fromInt maxGapDays))
              val () =
                if IntInf.> (IntInf.* (IntInf.fromInt (#numPaths cfg), estSteps), IntInf.fromInt maxScenarioCells) then
                  fail (whereName, "estimated simulation cell budget exceeds maxScenarioCells ("
                        ^ Int.toString maxScenarioCells ^ ")")
                else ()
            in
              buildTimeGrid {
                asOf = asOf,
                horizon = horizonDate,
                requiredDates = Vector.fromList reqList,
                maxStepsPerYear = #maxStepsPerYear cfg
              }
            end

      val cube = simulate cfg {market = market, dependencies = deps, dates = dates}
      val numSteps = Vector.length (#dates cube)
      val numPaths = #numPaths cube
      val sched = evaluateContractToSchedule (whereName, cube, market, fixings, #lsmPolynomialDegree (#model cfg), contract)
      val totalDefl = sumScheduleFrom (sched, 0, numSteps, numPaths)
      val pivotNum = #numeraire (Vector.sub (#ccyVec cube, 0))
      val pivotCcy = #pivotCcy cube
      val scale0 = Array.sub (pivotNum, 0) * fxSpotAt cube {base = pivotCcy, quote = reportingCurrency, stepIdx = 0, pathIdx = 0}
      val vals : real Array.array = Array.tabulate (numPaths, fn p => Array.sub (totalDefl, p) * scale0)

      fun sumArr (i, acc) =
        if i >= numPaths then acc else sumArr (i + 1, acc + Array.sub (vals, i))
      val meanVal = sumArr (0, 0.0) / Real.fromInt numPaths

      val seVal =
        if numPaths <= 1 then 0.0
        else if #antithetic cfg then
          let
            val nPairs = numPaths div 2
            val isOdd = (numPaths mod 2) = 1
          in
            if nPairs <= 1 then
              let
                fun sumSq (p, acc) =
                  if p >= numPaths then acc
                  else
                    let val d = Array.sub (vals, p) - meanVal
                    in sumSq (p + 1, acc + d * d) end
              in
                Math.sqrt (sumSq (0, 0.0) / Real.fromInt (numPaths * (numPaths - 1)))
              end
            else
              let
                fun sumPairMean (k, acc) =
                  if k >= nPairs then acc
                  else sumPairMean (k + 1, acc + 0.5 * (Array.sub (vals, 2 * k) + Array.sub (vals, 2 * k + 1)))
                val pairMean = sumPairMean (0, 0.0) / Real.fromInt nPairs
                fun sumPairSq (k, acc) =
                  if k >= nPairs then acc
                  else
                    let
                      val z = 0.5 * (Array.sub (vals, 2 * k) + Array.sub (vals, 2 * k + 1)) - pairMean
                    in
                      sumPairSq (k + 1, acc + z * z)
                    end
                val varPairs = sumPairSq (0, 0.0) / Real.fromInt (nPairs - 1)
              in
                if not isOdd then
                  Math.sqrt (varPairs / Real.fromInt nPairs)
                else
                  let
                    fun sumAllSq (p, acc) =
                      if p >= numPaths then acc
                      else
                        let val d = Array.sub (vals, p) - meanVal
                        in sumAllSq (p + 1, acc + d * d) end
                    val varSingle = sumAllSq (0, 0.0) / Real.fromInt (numPaths - 1)
                    val nf = Real.fromInt numPaths
                  in
                    Math.sqrt ((4.0 * Real.fromInt nPairs * varPairs + varSingle) / (nf * nf))
                  end
              end
          end
        else
          let
            fun sumSq (p, acc) =
              if p >= numPaths then acc
              else
                let val d = Array.sub (vals, p) - meanVal
                in sumSq (p + 1, acc + d * d) end
            val s2 = sumSq (0, 0.0) / Real.fromInt (numPaths - 1)
          in
            Math.sqrt (s2 / Real.fromInt numPaths)
          end
    in
      {
        mean = Money.money (reportingCurrency, meanVal),
        stdError = seVal,
        ci95Lo = meanVal - z95 * seVal,
        ci95Hi = meanVal + z95 * seVal,
        effectivePaths = numPaths
      }
    end
end
