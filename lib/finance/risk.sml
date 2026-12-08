(* Dependency-filtered incremental bump-and-reprice sensitivity engine with
   valuation caching, CRN variance reduction, ISDA SIMM CRIF / Basel III FRTB
   SBA-ready risk records, Fair Value and XVA Greeks, and desk risk ladders
   (docs/plans/lib/finance.md, M11). *)

(* Implements: RISK *)
structure Risk :> RISK =
struct
  (* ---- Public Constants & Types ---- *)

  datatype diff_scheme =
      ForwardDiff
    | CentralDiff

  datatype measure_kind =
      BaseValue
    | DeltaMeasure
    | GammaMeasure
    | VegaMeasure
    | CurvatureMeasure
    | ThetaMeasure

  type bump_config = {
    scheme : diff_scheme,
    rateBumpBps : real,
    creditBumpBps : real,
    fxSpotPct : real,
    equitySpotPct : real,
    volShiftAbs : real,
    correlationShift : real,
    thetaDays : int
  }

  type sensitivity = {
    tradeId : string option,
    nettingSetId : string option,
    riskClass : Money.risk_class,
    factor : Money.risk_factor_key,
    bucket : string,
    tenor : string option,
    qualifier : string option,
    measure : measure_kind,
    currency : Money.currency,
    value : real
  }

  val maxBumpFactors : int = 4096

  val defaultBumpConfig : bump_config = {
    scheme = CentralDiff,
    rateBumpBps = 1.0,
    creditBumpBps = 1.0,
    fxSpotPct = 0.01,
    equitySpotPct = 0.01,
    volShiftAbs = 0.01,
    correlationShift = 0.01,
    thetaDays = 1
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

  fun avlFoldl (f, acc, t) =
    case t of
      AvlEmpty => acc
    | AvlNode (_, k, v, l, r) =>
        let
          val acc1 = avlFoldl (f, acc, l)
          val acc2 = f (k, v, acc1)
        in
          avlFoldl (f, acc2, r)
        end

  fun avlToList t =
    List.rev (avlFoldl (fn (k, v, acc) => (k, v) :: acc, [], t))

  (* ---- Mutable Incremental Valuation Cache ---- *)

  type valuation_cache = {
    entries : (string, Money.amount) avl ref,
    tradeHits : int ref,
    tradeMisses : int ref,
    curveRebuildsSaved : int ref
  }

  fun newCache () : valuation_cache = {
    entries = ref (AvlEmpty : (string, Money.amount) avl),
    tradeHits = ref 0,
    tradeMisses = ref 0,
    curveRebuildsSaved = ref 0
  }

  fun clearCache (c : valuation_cache) : unit =
    (#entries c := (AvlEmpty : (string, Money.amount) avl);
     #tradeHits c := 0;
     #tradeMisses c := 0;
     #curveRebuildsSaved c := 0)

  fun cacheStats (c : valuation_cache) : {
        tradeHits : int,
        tradeMisses : int,
        curveRebuildsSaved : int
      } = {
    tradeHits = ! (#tradeHits c),
    tradeMisses = ! (#tradeMisses c),
    curveRebuildsSaved = ! (#curveRebuildsSaved c)
  }

  fun bumpSaved (c : valuation_cache, n : int) : unit =
    #curveRebuildsSaved c := ! (#curveRebuildsSaved c) + n

  (* ---- General Helpers & Validation ---- *)

  fun fail (whereName : string, msg : string) : 'a =
    raise Money.FinanceError ("Risk." ^ whereName ^ ": " ^ msg)

  fun tryOpt (f : unit -> 'a) : 'a option =
    SOME (f ()) handle Money.FinanceError _ => NONE

  fun fmtReal (x : real) : string =
    let
      val clean = if Real.== (x, 0.0) then 0.0 else x
    in
      Real.fmt (StringCvt.SCI (SOME 12)) clean
    end

  fun sha256Parts (parts : string list) : string =
    let
      val ctx = List.foldl (fn (s, c) => Sha256.update (c, s)) Sha256.empty parts
    in
      Hex.fromBytes (Sha256.finish ctx)
    end

  fun mergeSort cmp xs =
    let
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xt, y :: yt) =
            if cmp (x, y) <> GREATER then x :: merge (xt, y :: yt)
            else y :: merge (x :: xt, yt)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], [])
            in merge (sort l, sort r) end
    in
      sort xs
    end

  fun dedupSorted cmp xs =
    let
      fun go ([], acc) = List.rev acc
        | go ([x], acc) = List.rev (x :: acc)
        | go (x :: (rest as y :: _), acc) =
            if cmp (x, y) = EQUAL then go (rest, acc)
            else go (rest, x :: acc)
    in
      go (mergeSort cmp xs, [])
    end

  fun checkPosFinite (whereName : string, label : string, x : real) : unit =
    if Real.isFinite x andalso x > 0.0 then ()
    else fail (whereName, label ^ " must be finite and strictly positive")

  fun validateBumpConfig (whereName : string, b : bump_config) : unit =
    let
      val () = checkPosFinite (whereName, "rateBumpBps", #rateBumpBps b)
      val () = checkPosFinite (whereName, "creditBumpBps", #creditBumpBps b)
      val () = checkPosFinite (whereName, "fxSpotPct", #fxSpotPct b)
      val () =
        if #fxSpotPct b >= 1.0 then fail (whereName, "fxSpotPct must be < 1.0")
        else ()
      val () = checkPosFinite (whereName, "equitySpotPct", #equitySpotPct b)
      val () =
        if #equitySpotPct b >= 1.0 then fail (whereName, "equitySpotPct must be < 1.0")
        else ()
      val () = checkPosFinite (whereName, "volShiftAbs", #volShiftAbs b)
      val () = checkPosFinite (whereName, "correlationShift", #correlationShift b)
      val () =
        if #correlationShift b >= 1.0 then fail (whereName, "correlationShift must be < 1.0")
        else ()
      val () =
        if #thetaDays b < 0 then fail (whereName, "thetaDays must be >= 0")
        else ()
    in
      ()
    end

  fun isParallelTag (s : string) : bool =
    s = "ALL" orelse s = "PARALLEL" orelse s = "*"

  (* ---- Cache Key Builders & Trade Dependency Extraction ---- *)

  fun productClassTag (pc : Legal.product_class) : string =
    case pc of
      Legal.CashProduct => "Cash"
    | Legal.FxProduct => "Fx"
    | Legal.EquityProduct => "Eq"
    | Legal.RatesProduct => "IR"
    | Legal.CreditProduct => "Cr"
    | Legal.HybridProduct => "Hyb"

  fun methodTag (meth : Pricing.method) : string =
    case meth of
      Pricing.Analytical => "ANA"
    | Pricing.AutoMethod => "AUTO"
    | Pricing.HestonFourier {v0, kappa, theta, xi, rho} =>
        "HEST:" ^ fmtReal v0 ^ ":" ^ fmtReal kappa ^ ":" ^ fmtReal theta ^ ":" ^ fmtReal xi ^ ":" ^ fmtReal rho
    | Pricing.Pde1d {spaceNodes, timeSteps, rannacherSteps, stdDevs} =>
        "PDE:" ^ Int.toString spaceNodes ^ ":" ^ Int.toString timeSteps
        ^ ":" ^ Int.toString rannacherSteps ^ ":" ^ fmtReal stdDevs
    | Pricing.MonteCarloMethod cfg =>
        let
          val m = #model cfg
          val gridTag =
            case #timeGrid cfg of
              NONE => "AUTO"
            | SOME g =>
                Int.toString (Vector.length g)
                ^ (if Vector.length g > 0 then
                     ":" ^ Int.toString (CivilDate.toRataDie (Vector.sub (g, 0)))
                     ^ ":" ^ Int.toString (CivilDate.toRataDie (Vector.sub (g, Vector.length g - 1)))
                   else "")
        in
          "MC:" ^ Int.toString (#numPaths cfg)
          ^ ":" ^ (if #antithetic cfg then "A" else "N")
          ^ ":" ^ Word64.toString (#seed cfg)
          ^ ":" ^ Int.toString (#maxStepsPerYear cfg)
          ^ ":" ^ gridTag
          ^ ":" ^ fmtReal (#meanReversion (#defaultHw1f m))
          ^ ":" ^ fmtReal (#sigma (#defaultHw1f m))
          ^ ":" ^ Int.toString (#lsmPolynomialDegree m)
        end

  fun tradeFullDeps (market : Market.t, repCcy : Money.currency, tr : Instrument.trade) : Money.market_id_set =
    let
      val inst = #instrument tr
      val baseDeps = Instrument.dependencies (market, inst)
      val ccys = Instrument.currencies (market, inst)
      val fxExtras =
        List.foldl (fn (c, acc) =>
          if c = repCcy then acc else Money.FxSpotId (c, repCcy) :: acc) [] ccys
    in
      Money.unionIds (baseDeps, Money.idsFromList fxExtras)
    end

  fun marketIdTag (id : Money.market_id) : string =
    case id of
      Money.YieldCurveId s => "YC:" ^ s
    | Money.FxSpotId (b, q) => "FX:" ^ Money.currencyCode b ^ "/" ^ Money.currencyCode q
    | Money.VolSurfaceId s => "VS:" ^ s
    | Money.EquitySpotId s => "EQ:" ^ s
    | Money.DividendCurveId s => "DV:" ^ s
    | Money.CreditCurveId s => "CR:" ^ s
    | Money.CorrelationMatrixId => "CM"

  fun fixingsSummaryForTrade (asOf : CivilDate.t, fixings : Market.fixings, inst : Instrument.t) : string =
    let
      fun fmtDefOpt (eid : string) : string =
        case Market.lookupDefault (fixings, eid) of
          NONE => "ALIVE"
        | SOME {defaultDate, realizedRecovery} =>
            "DEF:" ^ Int.toString (CivilDate.toRataDie defaultDate) ^ ":" ^ fmtReal realizedRecovery
      fun fmtSchedFixings (idx : string, spec : BusinessCalendar.schedule_spec) : string =
        let
          val ds =
            (BusinessCalendar.generateSchedule spec)
            handle CivilDate.CalendarError _ => []
          val parts =
            List.foldl (fn (d, acc) =>
              if CivilDate.compare (d, asOf) = LESS then
                case Market.lookupFixing (fixings, idx, d) of
                  SOME v => (Int.toString (CivilDate.toRataDie d) ^ "=" ^ fmtReal v ^ ";") :: acc
                | NONE => acc
              else acc) [] ds
        in
          String.concat (List.rev parts)
        end
    in
      case inst of
        Instrument.Bond {issuerEntityId, coupon, ...} =>
          let
            val defTag = case issuerEntityId of NONE => "" | SOME eid => fmtDefOpt eid
            val fltTag =
              case coupon of
                Instrument.FloatingRateBond {indexName, schedule, ...} => fmtSchedFixings (indexName, schedule)
              | _ => ""
          in
            defTag ^ "|" ^ fltTag
          end
      | Instrument.InterestRateSwap {fixingIndexId, floatSchedule, ...} =>
          fmtSchedFixings (fixingIndexId, floatSchedule)
      | Instrument.CapFloor {fixingIndexId, schedule, ...} =>
          fmtSchedFixings (fixingIndexId, schedule)
      | Instrument.CreditDefaultSwap {referenceEntityId, ...} =>
          fmtDefOpt referenceEntityId
      | Instrument.EquityOption {ticker, barrier, asian, ...} =>
          let
            fun collectObsVec v =
              Vector.foldl (fn (d, acc) =>
                if CivilDate.compare (d, asOf) = LESS then
                  case Market.lookupFixing (fixings, ticker, d) of
                    SOME x => (Int.toString (CivilDate.toRataDie d) ^ "=" ^ fmtReal x ^ ";") :: acc
                  | NONE => acc
                else acc) [] v
            val bParts =
              case barrier of
                SOME {observationDates = SOME v, ...} => collectObsVec v
              | _ => []
            val aParts =
              case asian of
                SOME (_, v) => collectObsVec v
              | NONE => []
          in
            String.concat (List.rev (bParts @ aParts))
          end
      | Instrument.FxOption {baseCcy, quoteCcy, barrier, ...} =>
          (case barrier of
             SOME {observationDates = SOME v, ...} =>
               let
                 val idx = Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
                 val parts =
                   Vector.foldl (fn (d, acc) =>
                     if CivilDate.compare (d, asOf) = LESS then
                       case Market.lookupFixing (fixings, idx, d) of
                         SOME x => (Int.toString (CivilDate.toRataDie d) ^ "=" ^ fmtReal x ^ ";") :: acc
                       | NONE => acc
                     else acc) [] v
               in
                 String.concat (List.rev parts)
               end
           | _ => "")
      | _ => ""
    end

  fun pricePortfolioCached (cache : valuation_cache) (meth : Pricing.method) ({market, fixings} : {
        market : Market.t,
        fixings : Market.fixings
      }) (pf : Instrument.portfolio) : Xva.portfolio_fair_value =
    let
      val () = Instrument.validatePortfolio pf
      val repCcy = #reportingCurrency pf
      val ourP = #ourParty pf
      val asOf = Market.asOf market
      val asOfStr = Int.toString (CivilDate.toRataDie asOf)
      val mTag = methodTag meth
      val repCode = Money.currencyCode repCcy
      val trades = #trades pf
      val n = Vector.length trades

      (* Per-call fingerprint memo so shared curves/surfaces are hashed at most once per market. *)
      val fpMemo : (Money.market_id, string) avl ref = ref (AvlEmpty : (Money.market_id, string) avl)
      fun getFp (id : Money.market_id) : string =
        case avlFind (Money.compareMarketId, !fpMemo, id) of
          SOME fp => fp
        | NONE =>
            let val fp = Market.componentFingerprint (market, id)
            in
              fpMemo := avlInsert (Money.compareMarketId, !fpMemo, id, fp);
              fp
            end

      fun evalTrade (tr : Instrument.trade) : string * Money.amount =
        let
          val deps = tradeFullDeps (market, repCcy, tr)
          val depParts =
            List.foldr (fn (id, acc) =>
              marketIdTag id :: "=" :: getFp id :: ";" :: acc) [] (Money.idsToList deps)
          val fixTag = fixingsSummaryForTrade (asOf, fixings, #instrument tr)
          val key = sha256Parts (
            [
              #id pf, "|", #id tr, "|", #ourParty tr, "|", #counterparty tr, "|",
              productClassTag (Instrument.productClass (#instrument tr)), "|",
              Int.toString (CivilDate.toRataDie (Instrument.maturity (#instrument tr))), "|",
              mTag, "|", repCode, "|", asOfStr, "|", fixTag, "|"
            ] @ depParts
          )
        in
          case avlFind (String.compare, ! (#entries cache), key) of
            SOME amt =>
              (#tradeHits cache := ! (#tradeHits cache) + 1;
               (#id tr, amt))
          | NONE =>
              let
                val () = #tradeMisses cache := ! (#tradeMisses cache) + 1
                val v = Pricing.priceTrade meth {
                  market = market,
                  fixings = fixings,
                  reportingCurrency = repCcy,
                  perspective = ourP
                } tr
                val amt = #npv v
                val () = #entries cache := avlInsert (String.compare, ! (#entries cache), key, amt)
              in
                (#id tr, amt)
              end
        end

      val tradeNpvs = Vector.tabulate (n, fn i => evalTrade (Vector.sub (trades, i)))
      val totalSum = Vector.foldl (fn ((_, amt), acc) => acc + #amount amt) 0.0 tradeNpvs
    in
      {
        portfolioId = #id pf,
        reportingCurrency = repCcy,
        totalNpv = Money.money (repCcy, totalSum),
        tradeNpvs = tradeNpvs
      }
    end

  (* ---- CRIF Metadata & Factor Relevance Analysis ---- *)

  fun buildVolSurfaceTickerMap (market : Market.t) : (string, string) avl =
    List.foldl (fn (fk, acc) =>
      case fk of
        Money.EquitySpotFactor {ticker} =>
          (case tryOpt (fn () => Market.equity (market, ticker)) of
             SOME eq => avlInsert (String.compare, acc, #volSurfaceId eq, ticker)
           | NONE => acc)
      | _ => acc) (AvlEmpty : (string, string) avl) (Market.riskFactors market)

  fun crifMetadata (
      market : Market.t,
      volToTicker : (string, string) avl,
      fk : Money.risk_factor_key
    ) : {
      riskClass : Money.risk_class,
      bucket : string,
      tenor : string option,
      qualifier : string option
    } =
    let
      val rc = Money.riskClassOf fk
    in
      case fk of
        Money.RatePillar {curveId, tenor} =>
          let
            val bkt =
              case tryOpt (fn () => Market.yieldCurve (market, curveId)) of
                SOME yc => Money.currencyCode (YieldCurve.currency yc)
              | NONE =>
                  if String.size curveId >= 3 then String.substring (curveId, 0, 3)
                  else curveId
          in
            {riskClass = rc, bucket = bkt, tenor = SOME tenor, qualifier = SOME curveId}
          end
      | Money.CreditPillar {entityId, tenor} =>
          {riskClass = rc, bucket = entityId, tenor = SOME tenor, qualifier = SOME entityId}
      | Money.FxSpotFactor {base, quote} =>
          let val pair = Money.currencyCode base ^ "/" ^ Money.currencyCode quote
          in {riskClass = rc, bucket = pair, tenor = NONE, qualifier = SOME pair} end
      | Money.EquitySpotFactor {ticker} =>
          {riskClass = rc, bucket = ticker, tenor = NONE, qualifier = SOME ticker}
      | Money.DividendFactor {ticker} =>
          {riskClass = rc, bucket = ticker, tenor = NONE, qualifier = SOME ("DIV:" ^ ticker)}
      | Money.VolFactor {surfaceId, expiry, strikeOrDelta} =>
          let
            val bkt =
              case avlFind (String.compare, volToTicker, surfaceId) of
                SOME tkr => tkr
              | NONE => surfaceId
            val tenOpt = if isParallelTag expiry then NONE else SOME expiry
            val qual =
              if isParallelTag strikeOrDelta then SOME surfaceId
              else SOME (surfaceId ^ ":" ^ strikeOrDelta)
          in
            {riskClass = rc, bucket = bkt, tenor = tenOpt, qualifier = qual}
          end
      | Money.CorrelationFactor {factorA, factorB} =>
          let val lbl = factorA ^ "|" ^ factorB
          in {riskClass = rc, bucket = lbl, tenor = NONE, qualifier = SOME lbl} end
    end

  fun mkSensitivity (
      market : Market.t,
      volToTicker : (string, string) avl,
      repCcy : Money.currency,
      fk : Money.risk_factor_key,
      meas : measure_kind,
      v : real
    ) : sensitivity =
    let
      val meta = crifMetadata (market, volToTicker, fk)
    in
      {
        tradeId = NONE,
        nettingSetId = NONE,
        riskClass = #riskClass meta,
        factor = fk,
        bucket = #bucket meta,
        tenor = #tenor meta,
        qualifier = #qualifier meta,
        measure = meas,
        currency = repCcy,
        value = v
      }
    end

  fun mkThetaSensitivity (repCcy : Money.currency, thetaDays : int, v : real) : sensitivity =
    let
      val code = Money.currencyCode repCcy
      val ten = Int.toString thetaDays ^ "D"
    in
      {
        tradeId = NONE,
        nettingSetId = NONE,
        riskClass = Money.Girr,
        factor = Money.RatePillar {curveId = code ^ "-THETA", tenor = ten},
        bucket = code,
        tenor = SOME ten,
        qualifier = SOME "THETA",
        measure = ThetaMeasure,
        currency = repCcy,
        value = v
      }
    end

  (* Precomputed dependency summary enabling sound O(log n) factor pre-filtering
     before calling Market.applyBump (saving curve re-bootstraps for unrelated factors). *)
  type dep_summary = {
    ids : Money.market_id_set,
    rateCreditCcys : Money.currency list,
    hasAnyFx : bool,
    hasCorr : bool
  }

  fun summarizeDeps (market : Market.t, ids : Money.market_id_set) : dep_summary =
    let
      val (ccys, hasFx, hasCorr) =
        List.foldl (fn (id, (cs, fxF, cmF)) =>
          case id of
            Money.YieldCurveId cid =>
              (case tryOpt (fn () => YieldCurve.currency (Market.yieldCurve (market, cid))) of
                 SOME c => (c :: cs, fxF, cmF)
               | NONE => (cs, fxF, cmF))
          | Money.CreditCurveId eid =>
              (case tryOpt (fn () => CreditCurve.currency (Market.creditCurve (market, eid))) of
                 SOME c => (c :: cs, fxF, cmF)
               | NONE => (cs, fxF, cmF))
          | Money.FxSpotId _ => (cs, true, cmF)
          | Money.CorrelationMatrixId => (cs, fxF, true)
          | _ => (cs, fxF, cmF)) ([], false, false) (Money.idsToList ids)
    in
      {
        ids = ids,
        rateCreditCcys = dedupSorted Money.compareCurrency ccys,
        hasAnyFx = hasFx,
        hasCorr = hasCorr
      }
    end

  fun factorCanAffectDeps (market : Market.t, ds : dep_summary, fk : Money.risk_factor_key) : bool =
    case fk of
      Money.RatePillar {curveId, ...} =>
        if Money.idMember (#ids ds, Money.YieldCurveId curveId) then true
        else
          (case tryOpt (fn () => YieldCurve.currency (Market.yieldCurve (market, curveId))) of
             SOME c => List.exists (fn dc => dc = c) (#rateCreditCcys ds)
           | NONE => true)
    | Money.CreditPillar {entityId, ...} =>
        Money.idMember (#ids ds, Money.CreditCurveId entityId)
    | Money.FxSpotFactor _ => #hasAnyFx ds
    | Money.EquitySpotFactor {ticker} =>
        Money.idMember (#ids ds, Money.EquitySpotId ticker)
    | Money.DividendFactor {ticker} =>
        Money.idMember (#ids ds, Money.EquitySpotId ticker)
        orelse Money.idMember (#ids ds, Money.DividendCurveId ticker)
    | Money.VolFactor {surfaceId, ...} =>
        Money.idMember (#ids ds, Money.VolSurfaceId surfaceId)
    | Money.CorrelationFactor _ => #hasCorr ds

  (* Validate that an explicit risk factor refers to an existing market component. *)
  fun validateFactorTarget (market : Market.t, fk : Money.risk_factor_key) : unit =
    case fk of
      Money.RatePillar {curveId, ...} => ignore (Market.yieldCurve (market, curveId))
    | Money.CreditPillar {entityId, ...} => ignore (Market.creditCurve (market, entityId))
    | Money.FxSpotFactor {base, quote} => ignore (Market.fxSpot (market, base, quote))
    | Money.EquitySpotFactor {ticker} => ignore (Market.equity (market, ticker))
    | Money.DividendFactor {ticker} => ignore (Market.equity (market, ticker))
    | Money.VolFactor {surfaceId, ...} => ignore (Market.volSurface (market, surfaceId))
    | Money.CorrelationFactor {factorA, factorB} =>
        if factorA = factorB then
          fail ("validateFactorTarget", "cannot bump diagonal/self correlation factor")
        else ()

  type bump_spec = {
    bumpUp : Market.bump_value,
    bumpDown : Market.bump_value,
    firstScale : real,
    secondScaleOpt : real option,
    primaryMeasure : measure_kind
  }

  fun bumpSpecForFactor (market : Market.t, bumps : bump_config, fk : Money.risk_factor_key) : bump_spec =
    case fk of
      Money.RatePillar _ =>
        let
          val bps = #rateBumpBps bumps
          val h = bps * 1.0e~4
        in
          {
            bumpUp = Market.ShiftAbsolute h,
            bumpDown = Market.ShiftAbsolute (~h),
            firstScale = bps,
            secondScaleOpt = SOME (bps * bps),
            primaryMeasure = DeltaMeasure
          }
        end
    | Money.CreditPillar _ =>
        let
          val bps = #creditBumpBps bumps
          val h = bps * 1.0e~4
        in
          {
            bumpUp = Market.ShiftAbsolute h,
            bumpDown = Market.ShiftAbsolute (~h),
            firstScale = bps,
            secondScaleOpt = NONE,
            primaryMeasure = DeltaMeasure
          }
        end
    | Money.FxSpotFactor {base, quote} =>
        let
          val s0 = Market.fxSpot (market, base, quote)
          val rel = #fxSpotPct bumps
          val dS = s0 * rel
        in
          {
            bumpUp = Market.ShiftRelative rel,
            bumpDown = Market.ShiftRelative (~rel),
            firstScale = dS,
            secondScaleOpt = SOME (dS * dS),
            primaryMeasure = DeltaMeasure
          }
        end
    | Money.EquitySpotFactor {ticker} =>
        let
          val s0 = #spot (Market.equity (market, ticker))
          val rel = #equitySpotPct bumps
          val dS = s0 * rel
        in
          {
            bumpUp = Market.ShiftRelative rel,
            bumpDown = Market.ShiftRelative (~rel),
            firstScale = dS,
            secondScaleOpt = SOME (dS * dS),
            primaryMeasure = DeltaMeasure
          }
        end
    | Money.DividendFactor _ =>
        let
          val h = 1.0e~4
        in
          {
            bumpUp = Market.ShiftAbsolute h,
            bumpDown = Market.ShiftAbsolute (~h),
            firstScale = 1.0,
            secondScaleOpt = NONE,
            primaryMeasure = DeltaMeasure
          }
        end
    | Money.VolFactor _ =>
        let
          val h = #volShiftAbs bumps
        in
          {
            bumpUp = Market.ShiftAbsolute h,
            bumpDown = Market.ShiftAbsolute (~h),
            firstScale = h / 0.01,
            secondScaleOpt = NONE,
            primaryMeasure = VegaMeasure
          }
        end
    | Money.CorrelationFactor _ =>
        let
          val h = #correlationShift bumps
        in
          {
            bumpUp = Market.ShiftAbsolute h,
            bumpDown = Market.ShiftAbsolute (~h),
            firstScale = h / 0.01,
            secondScaleOpt = NONE,
            primaryMeasure = DeltaMeasure
          }
        end

  (* Project forward fixings for any reset/observation date in [asOf, newAsOf)
     during Theta roll so spot-starting swaps/FRNs/caps/barriers price cleanly. *)
  fun rollFixingsForTheta (
      market : Market.t,
      fixings : Market.fixings,
      pf : Instrument.portfolio,
      newAsOf : CivilDate.t
    ) : Market.fixings =
    let
      val asOf = Market.asOf market
      fun inRollWindow (d : CivilDate.t) : bool =
        CivilDate.compare (d, asOf) <> LESS andalso CivilDate.compare (d, newAsOf) = LESS

      fun addSchedProjFixings (
          fx : Market.fixings,
          projCurveId : string,
          fixingIdx : string,
          dc : BusinessCalendar.day_count,
          sched : BusinessCalendar.schedule_spec
        ) : Market.fixings =
        let
          val ds =
            (BusinessCalendar.generateSchedule sched)
            handle CivilDate.CalendarError _ => []
          val projOpt = tryOpt (fn () => Market.yieldCurve (market, projCurveId))
          fun walk (dates, acc) =
            case dates of
              d1 :: (rest as d2 :: _) =>
                let
                  val acc' =
                    if inRollWindow d1 andalso not (Option.isSome (Market.lookupFixing (acc, fixingIdx, d1))) then
                      case projOpt of
                        SOME pc =>
                          (case tryOpt (fn () => YieldCurve.forwardRate (pc, dc, d1, d2)) of
                             SOME r => Market.addFixing (acc, fixingIdx, d1, r)
                           | NONE => acc)
                      | NONE => acc
                    else acc
                in
                  walk (rest, acc')
                end
            | _ => acc
        in
          walk (ds, fx)
        end

      fun addTradeFixings (tr : Instrument.trade, fx : Market.fixings) : Market.fixings =
        case #instrument tr of
          Instrument.InterestRateSwap {floatSchedule, floatDayCount, projectionCurveId, fixingIndexId, ...} =>
            addSchedProjFixings (fx, projectionCurveId, fixingIndexId, floatDayCount, floatSchedule)
        | Instrument.CapFloor {schedule, dayCount, projectionCurveId, fixingIndexId, ...} =>
            addSchedProjFixings (fx, projectionCurveId, fixingIndexId, dayCount, schedule)
        | Instrument.Bond {coupon = Instrument.FloatingRateBond {indexCurveId, indexName, schedule, dayCount, ...}, ...} =>
            addSchedProjFixings (fx, indexCurveId, indexName, dayCount, schedule)
        | Instrument.EquityOption {ticker, barrier, asian, ...} =>
            let
              fun addObsVec (v, acc) =
                Vector.foldl (fn (d, a) =>
                  if inRollWindow d andalso not (Option.isSome (Market.lookupFixing (a, ticker, d))) then
                    case tryOpt (fn () => Market.equityForward (market, ticker, d)) of
                      SOME s => Market.addFixing (a, ticker, d, s)
                    | NONE => a
                  else a) acc v
              val fx1 =
                case barrier of
                  SOME {observationDates = SOME v, ...} => addObsVec (v, fx)
                | _ => fx
            in
              case asian of
                SOME (_, v) => addObsVec (v, fx1)
              | NONE => fx1
            end
        | Instrument.FxOption {baseCcy, quoteCcy, barrier = SOME {observationDates = SOME v, ...}, ...} =>
            let
              val idx = Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
            in
              Vector.foldl (fn (d, a) =>
                if inRollWindow d andalso not (Option.isSome (Market.lookupFixing (a, idx, d))) then
                  case tryOpt (fn () => Market.fxForward (market, baseCcy, quoteCcy, d)) of
                    SOME r => Market.addFixing (a, idx, d, r)
                  | NONE => a
                else a) fx v
            end
        | _ => fx
    in
      Vector.foldl addTradeFixings fixings (#trades pf)
    end

  (* ---- Public Fair Value Sensitivities ---- *)

  fun fairValueSensitivities ({cache, method, bumps, factors} : {
        cache : valuation_cache option,
        method : Pricing.method,
        bumps : bump_config,
        factors : Money.risk_factor_key list option
      }) ({market, fixings} : {
        market : Market.t,
        fixings : Market.fixings
      }) (pf : Instrument.portfolio) : sensitivity vector =
    let
      val whereName = "fairValueSensitivities"
      val () = validateBumpConfig (whereName, bumps)
      val () = Instrument.validatePortfolio pf
      val repCcy = #reportingCurrency pf
      val activeCache = case cache of SOME c => c | NONE => newCache ()
      val trades = #trades pf
      val pfDeps =
        Vector.foldl (fn (tr, acc) => Money.unionIds (acc, tradeFullDeps (market, repCcy, tr)))
          Money.emptyIds trades
      val depSum = summarizeDeps (market, pfDeps)
      val volToTicker = buildVolSurfaceTickerMap market

      val factorList =
        case factors of
          SOME fs =>
            if List.length fs > maxBumpFactors then
              fail (whereName, "factor count (" ^ Int.toString (List.length fs)
                    ^ ") exceeds maxBumpFactors (" ^ Int.toString maxBumpFactors ^ ")")
            else fs
        | NONE =>
            let
              val allFs = Market.riskFactors market
              val () =
                if List.length allFs > maxBumpFactors then
                  fail (whereName, "market risk factor count (" ^ Int.toString (List.length allFs)
                        ^ ") exceeds maxBumpFactors (" ^ Int.toString maxBumpFactors ^ ")")
                else ()
              val (relRev, skipped) =
                List.foldl (fn (fk, (acc, sk)) =>
                  if factorCanAffectDeps (market, depSum, fk) then (fk :: acc, sk)
                  else (acc, sk + 1)) ([], 0) allFs
              val () = if skipped > 0 then bumpSaved (activeCache, skipped) else ()
            in
              List.rev relRev
            end

      val baseVal = #amount (#totalNpv (pricePortfolioCached activeCache method {market = market, fixings = fixings} pf))

      fun evalFactor (fk : Money.risk_factor_key, acc : sensitivity list) : sensitivity list =
        let
          val () = validateFactorTarget (market, fk)
          val spec = bumpSpecForFactor (market, bumps, fk)
        in
          if not (factorCanAffectDeps (market, depSum, fk)) then
            let
              val () = bumpSaved (activeCache, 1)
              val s1 = mkSensitivity (market, volToTicker, repCcy, fk, #primaryMeasure spec, 0.0)
            in
              case (#scheme bumps, #secondScaleOpt spec) of
                (CentralDiff, SOME _) =>
                  mkSensitivity (market, volToTicker, repCcy, fk, GammaMeasure, 0.0) :: s1 :: acc
              | _ => s1 :: acc
            end
          else
            let
              val (mUp, dirtyUp) = Market.applyBump (market, (fk, #bumpUp spec))
              val vUp =
                if Money.disjointIds (dirtyUp, pfDeps) then
                  (bumpSaved (activeCache, 1); baseVal)
                else
                  #amount (#totalNpv (pricePortfolioCached activeCache method {market = mUp, fixings = fixings} pf))
            in
              case #scheme bumps of
                ForwardDiff =>
                  let
                    val d1 = (vUp - baseVal) / #firstScale spec
                  in
                    mkSensitivity (market, volToTicker, repCcy, fk, #primaryMeasure spec, d1) :: acc
                  end
              | CentralDiff =>
                  (case tryOpt (fn () => Market.applyBump (market, (fk, #bumpDown spec))) of
                     SOME (mDown, dirtyDown) =>
                       let
                         val vDown =
                           if Money.disjointIds (dirtyDown, pfDeps) then
                             (bumpSaved (activeCache, 1); baseVal)
                           else
                             #amount (#totalNpv (pricePortfolioCached activeCache method {market = mDown, fixings = fixings} pf))
                         val d1 = (vUp - vDown) / (2.0 * #firstScale spec)
                         val s1 = mkSensitivity (market, volToTicker, repCcy, fk, #primaryMeasure spec, d1)
                       in
                         case #secondScaleOpt spec of
                           SOME s2 =>
                             let val g = (vUp - 2.0 * baseVal + vDown) / s2
                             in mkSensitivity (market, volToTicker, repCcy, fk, GammaMeasure, g) :: s1 :: acc end
                         | NONE => s1 :: acc
                       end
                   | NONE =>
                       let
                         val d1 = (vUp - baseVal) / #firstScale spec
                       in
                         mkSensitivity (market, volToTicker, repCcy, fk, #primaryMeasure spec, d1) :: acc
                       end)
            end
        end

      val risksRev = List.foldl evalFactor [] factorList
      val risksRevWithTheta =
        if #thetaDays bumps > 0 andalso Vector.length trades > 0 then
          let
            val rolledDate =
              (CivilDate.addDays (Market.asOf market, #thetaDays bumps))
              handle CivilDate.CalendarError msg => fail (whereName, msg)
            val mRolled = Market.rollAsOf (market, rolledDate)
            val fxRolled = rollFixingsForTheta (market, fixings, pf, rolledDate)
            val vRolled =
              #amount (#totalNpv (pricePortfolioCached activeCache method {market = mRolled, fixings = fxRolled} pf))
          in
            mkThetaSensitivity (repCcy, #thetaDays bumps, vRolled - baseVal) :: risksRev
          end
        else risksRev
    in
      Vector.fromList (List.rev risksRevWithTheta)
    end

  (* ---- Public XVA Sensitivities (Per-Netting-Set Dependency Filtering + CRN) ---- *)

  fun addCcyFxIds (
      market : Market.t,
      ccy : Money.currency,
      repCcy : Money.currency,
      acc : Money.market_id list
    ) : Money.market_id list =
    let
      val acc1 =
        case tryOpt (fn () => Market.discountCurveForCurrency (market, ccy)) of
          SOME yc => Money.YieldCurveId (YieldCurve.id yc) :: acc
        | NONE => acc
    in
      if ccy = repCcy then acc1 else Money.FxSpotId (ccy, repCcy) :: acc1
    end

  fun corrFactorMatchesNs (
      market : Market.t,
      nsDeps : Money.market_id_set,
      wwrEnabled : bool,
      factorName : string
    ) : bool =
    let
      val ids = Money.idsToList nsDeps
      fun hasCcy code =
        List.exists (fn id =>
          case id of
            Money.YieldCurveId cid =>
              (case tryOpt (fn () => Money.currencyCode (YieldCurve.currency (Market.yieldCurve (market, cid)))) of
                 SOME c => c = code
               | NONE => false)
          | Money.FxSpotId (b, q) => Money.currencyCode b = code orelse Money.currencyCode q = code
          | Money.EquitySpotId tkr =>
              (case tryOpt (fn () => Money.currencyCode (#currency (Market.equity (market, tkr)))) of
                 SOME c => c = code
               | NONE => false)
          | Money.CreditCurveId eid =>
              (case tryOpt (fn () => Money.currencyCode (CreditCurve.currency (Market.creditCurve (market, eid)))) of
                 SOME c => c = code
               | NONE => false)
          | _ => false) ids
    in
      if String.isPrefix "IR:" factorName then
        hasCcy (String.extract (factorName, 3, NONE))
      else if String.isPrefix "FX:" factorName then
        let
          val body = String.extract (factorName, 3, NONE)
          val parts = String.fields (fn c => c = #"/") body
        in
          case parts of
            [c1, c2] => hasCcy c1 andalso hasCcy c2
          | _ => false
        end
      else if String.isPrefix "EQ:" factorName then
        Money.idMember (nsDeps, Money.EquitySpotId (String.extract (factorName, 3, NONE)))
      else if String.isPrefix "CR:" factorName then
        wwrEnabled andalso Money.idMember (nsDeps, Money.CreditCurveId (String.extract (factorName, 3, NONE)))
      else
        Money.idMember (nsDeps, Money.EquitySpotId factorName)
        orelse (wwrEnabled andalso Money.idMember (nsDeps, Money.CreditCurveId factorName))
    end

  fun xvaSensitivities ({cache, xvaConfig, bumps, factors} : {
        cache : valuation_cache option,
        xvaConfig : Xva.config,
        bumps : bump_config,
        factors : Money.risk_factor_key list option
      }) ({market, fixings, legalBook} : {
        market : Market.t,
        fixings : Market.fixings,
        legalBook : Legal.book
      }) (pf : Instrument.portfolio) : {
        fairValueRisks : sensitivity vector,
        cvaRisks : sensitivity vector,
        totalXvaRisks : sensitivity vector
      } =
    let
      val whereName = "xvaSensitivities"
      val () = validateBumpConfig (whereName, bumps)
      val () = Instrument.validatePortfolio pf
      val repCcy = #reportingCurrency pf
      val ourP = #ourParty pf
      val asOf = Market.asOf market
      val activeCache = case cache of SOME c => c | NONE => newCache ()
      val trades = #trades pf
      val nTrades = Vector.length trades

      (* Enforce maxBumpFactors eagerly even on empty portfolios. *)
      val () =
        case factors of
          SOME fs =>
            if List.length fs > maxBumpFactors then
              fail (whereName, "factor count (" ^ Int.toString (List.length fs)
                    ^ ") exceeds maxBumpFactors (" ^ Int.toString maxBumpFactors ^ ")")
            else ()
        | NONE =>
            let val allFs = Market.riskFactors market
            in
              if List.length allFs > maxBumpFactors then
                fail (whereName, "market risk factor count (" ^ Int.toString (List.length allFs)
                      ^ ") exceeds maxBumpFactors (" ^ Int.toString maxBumpFactors ^ ")")
              else ()
            end
    in
      if nTrades = 0 then
        {
          fairValueRisks = Vector.fromList [],
          cvaRisks = Vector.fromList [],
          totalXvaRisks = Vector.fromList []
        }
      else
        let
          val tradeMap : (string, Instrument.trade) avl =
            Vector.foldl (fn (tr, acc) => avlInsert (String.compare, acc, #id tr, tr))
              (AvlEmpty : (string, Instrument.trade) avl) trades
          val nettingSets = Legal.resolveNettingSets {
            asOf = asOf,
            ourParty = ourP,
            legalBook = legalBook,
            trades = Instrument.toLegalRefs pf
          }
          val ourPartyRec = Legal.party (legalBook, ourP)
          val ourCredDep =
            case tryOpt (fn () => Market.creditCurve (market, #creditCurveId ourPartyRec)) of
              SOME _ => Money.singleId (Money.CreditCurveId (#creditCurveId ourPartyRec))
            | NONE => Money.emptyIds
          val repBaseDeps = Money.idsFromList (addCcyFxIds (market, repCcy, repCcy, []))
          val wwrEnabled = #wrongWayCorrelation xvaConfig

          (* Build per-netting-set sub-portfolio, dependency set, and base XVA report. *)
          val nsEntries =
            Vector.fromList (List.map (fn (ns : Legal.netting_set) =>
              let
                val nsTrades =
                  Vector.fromList (List.map (fn tid =>
                    case avlFind (String.compare, tradeMap, tid) of
                      SOME t => t
                    | NONE => fail (whereName, "internal error: missing trade " ^ tid)) (#allTradeIds ns))
                val subPf : Instrument.portfolio = {
                  id = #id pf ^ ":" ^ #nettingSetId ns,
                  ourParty = ourP,
                  reportingCurrency = repCcy,
                  trades = nsTrades
                }
                val tDeps =
                  Vector.foldl (fn (tr, acc) =>
                    let
                      val inst = #instrument tr
                      val dInst = Instrument.dependencies (market, inst)
                      val extra = List.foldl (fn (c, a) => addCcyFxIds (market, c, repCcy, a))
                                    [] (Instrument.currencies (market, inst))
                    in
                      Money.unionIds (acc, Money.unionIds (dInst, Money.idsFromList extra))
                    end) repBaseDeps nsTrades
                val lDeps = Legal.dependenciesOfNettingSet (legalBook, ns)
                val csaExtra =
                  List.foldl (fn (pl : Legal.collateral_pool, a) =>
                    case #csa pl of
                      NONE => a
                    | SOME annex => addCcyFxIds (market, #baseCurrency annex, repCcy, a)) [] (#pools ns)
                val nsDeps = Money.unionIds (
                  Money.unionIds (tDeps, lDeps),
                  Money.unionIds (ourCredDep, Money.idsFromList csaExtra))
                val baseRep = Xva.valuePortfolioXva xvaConfig {
                  market = market,
                  fixings = fixings,
                  legalBook = legalBook
                } subPf
              in
                {
                  ns = ns,
                  subPf = subPf,
                  deps = nsDeps,
                  depSum = summarizeDeps (market, nsDeps),
                  baseTotals = #totals baseRep
                }
              end) nettingSets)

          val allNsDeps =
            Vector.foldl (fn (e, acc) => Money.unionIds (acc, #deps e)) Money.emptyIds nsEntries
          val allDepSum = summarizeDeps (market, allNsDeps)
          val volToTicker = buildVolSurfaceTickerMap market

          fun factorCanAffectAnyNs (fk : Money.risk_factor_key) : bool =
            case fk of
              Money.CorrelationFactor {factorA, factorB} =>
                Vector.exists (fn e =>
                  corrFactorMatchesNs (market, #deps e, wwrEnabled, factorA)
                  andalso corrFactorMatchesNs (market, #deps e, wwrEnabled, factorB)) nsEntries
            | _ => factorCanAffectDeps (market, allDepSum, fk)

          fun factorCanAffectNsEntry (e : {
                ns : Legal.netting_set,
                subPf : Instrument.portfolio,
                deps : Money.market_id_set,
                depSum : dep_summary,
                baseTotals : Xva.xva_amounts
              }, fk : Money.risk_factor_key, dirtyIds : Money.market_id_set) : bool =
            case fk of
              Money.CorrelationFactor {factorA, factorB} =>
                corrFactorMatchesNs (market, #deps e, wwrEnabled, factorA)
                andalso corrFactorMatchesNs (market, #deps e, wwrEnabled, factorB)
            | _ => not (Money.disjointIds (dirtyIds, #deps e))

          val factorList =
            case factors of
              SOME fs => fs
            | NONE =>
                let
                  val allFs = Market.riskFactors market
                  val (relRev, skipped) =
                    List.foldl (fn (fk, (acc, sk)) =>
                      if factorCanAffectAnyNs fk then (fk :: acc, sk)
                      else (acc, sk + 1)) ([], 0) allFs
                  val () = if skipped > 0 then bumpSaved (activeCache, skipped) else ()
                in
                  List.rev relRev
                end

          val (baseFv, baseCva, baseTotXva) =
            Vector.foldl (fn (e, (fv, cv, tx)) =>
              let val t = #baseTotals e
              in (fv + #baseFairValue t, cv + #cva t, tx + #totalXva t) end)
              (0.0, 0.0, 0.0) nsEntries

          fun evalBumped (fk : Money.risk_factor_key, mBumped : Market.t, dirtyIds : Money.market_id_set)
              : real * real * real =
            Vector.foldl (fn (e, (fvAcc, cvaAcc, txAcc)) =>
              if not (factorCanAffectNsEntry (e, fk, dirtyIds)) then
                let
                  val () = bumpSaved (activeCache, 1)
                  val t = #baseTotals e
                in
                  (fvAcc + #baseFairValue t, cvaAcc + #cva t, txAcc + #totalXva t)
                end
              else
                let
                  val rep = Xva.valuePortfolioXva xvaConfig {
                    market = mBumped,
                    fixings = fixings,
                    legalBook = legalBook
                  } (#subPf e)
                  val t = #totals rep
                in
                  (fvAcc + #baseFairValue t, cvaAcc + #cva t, txAcc + #totalXva t)
                end) (0.0, 0.0, 0.0) nsEntries

          fun stepFactor (
              fk : Money.risk_factor_key,
              (fvAcc : sensitivity list, cvaAcc : sensitivity list, txAcc : sensitivity list)
            ) : sensitivity list * sensitivity list * sensitivity list =
            let
              val () = validateFactorTarget (market, fk)
              val spec = bumpSpecForFactor (market, bumps, fk)
              fun push3 (meas, dFv, dCva, dTx, (a1, a2, a3)) =
                (mkSensitivity (market, volToTicker, repCcy, fk, meas, dFv) :: a1,
                 mkSensitivity (market, volToTicker, repCcy, fk, meas, dCva) :: a2,
                 mkSensitivity (market, volToTicker, repCcy, fk, meas, dTx) :: a3)
            in
              if not (factorCanAffectAnyNs fk) then
                let
                  val () = bumpSaved (activeCache, Vector.length nsEntries)
                  val r1 = push3 (#primaryMeasure spec, 0.0, 0.0, 0.0, (fvAcc, cvaAcc, txAcc))
                in
                  case (#scheme bumps, #secondScaleOpt spec) of
                    (CentralDiff, SOME _) => push3 (GammaMeasure, 0.0, 0.0, 0.0, r1)
                  | _ => r1
                end
              else
                let
                  val (mUp, dirtyUp) = Market.applyBump (market, (fk, #bumpUp spec))
                  val (fvUp, cvaUp, txUp) = evalBumped (fk, mUp, dirtyUp)
                in
                  case #scheme bumps of
                    ForwardDiff =>
                      let
                        val sc = #firstScale spec
                      in
                        push3 (#primaryMeasure spec,
                          (fvUp - baseFv) / sc,
                          (cvaUp - baseCva) / sc,
                          (txUp - baseTotXva) / sc,
                          (fvAcc, cvaAcc, txAcc))
                      end
                  | CentralDiff =>
                      (case tryOpt (fn () => Market.applyBump (market, (fk, #bumpDown spec))) of
                         SOME (mDown, dirtyDown) =>
                           let
                             val (fvDown, cvaDown, txDown) = evalBumped (fk, mDown, dirtyDown)
                             val sc2 = 2.0 * #firstScale spec
                             val r1 = push3 (#primaryMeasure spec,
                               (fvUp - fvDown) / sc2,
                               (cvaUp - cvaDown) / sc2,
                               (txUp - txDown) / sc2,
                               (fvAcc, cvaAcc, txAcc))
                           in
                             case #secondScaleOpt spec of
                               SOME s2 =>
                                 push3 (GammaMeasure,
                                   (fvUp - 2.0 * baseFv + fvDown) / s2,
                                   (cvaUp - 2.0 * baseCva + cvaDown) / s2,
                                   (txUp - 2.0 * baseTotXva + txDown) / s2,
                                   r1)
                             | NONE => r1
                           end
                       | NONE =>
                           let
                             val sc = #firstScale spec
                           in
                             push3 (#primaryMeasure spec,
                               (fvUp - baseFv) / sc,
                               (cvaUp - baseCva) / sc,
                               (txUp - baseTotXva) / sc,
                               (fvAcc, cvaAcc, txAcc))
                           end)
                end
            end

          val (fvRev0, cvaRev0, txRev0) = List.foldl stepFactor ([], [], []) factorList

          val (fvRev, cvaRev, txRev) =
            if #thetaDays bumps > 0 then
              let
                val rolledDate =
                  (CivilDate.addDays (asOf, #thetaDays bumps))
                  handle CivilDate.CalendarError msg => fail (whereName, msg)
                val mRolled = Market.rollAsOf (market, rolledDate)
                val fxRolled = rollFixingsForTheta (market, fixings, pf, rolledDate)
                val (fvR, cvaR, txR) =
                  Vector.foldl (fn (e, (a1, a2, a3)) =>
                    let
                      val rep = Xva.valuePortfolioXva xvaConfig {
                        market = mRolled,
                        fixings = fxRolled,
                        legalBook = legalBook
                      } (#subPf e)
                      val t = #totals rep
                    in
                      (a1 + #baseFairValue t, a2 + #cva t, a3 + #totalXva t)
                    end) (0.0, 0.0, 0.0) nsEntries
              in
                (mkThetaSensitivity (repCcy, #thetaDays bumps, fvR - baseFv) :: fvRev0,
                 mkThetaSensitivity (repCcy, #thetaDays bumps, cvaR - baseCva) :: cvaRev0,
                 mkThetaSensitivity (repCcy, #thetaDays bumps, txR - baseTotXva) :: txRev0)
              end
            else (fvRev0, cvaRev0, txRev0)
        in
          {
            fairValueRisks = Vector.fromList (List.rev fvRev),
            cvaRisks = Vector.fromList (List.rev cvaRev),
            totalXvaRisks = Vector.fromList (List.rev txRev)
          }
        end
    end

  (* ---- Desk Risk Aggregators ---- *)

  fun pv01 ({cache, method, curveId} : {
        cache : valuation_cache option,
        method : Pricing.method,
        curveId : string
      }) ({market, fixings} : {
        market : Market.t,
        fixings : Market.fixings
      }) (pf : Instrument.portfolio) : Money.amount =
    let
      val () = Instrument.validatePortfolio pf
      val _ = Market.yieldCurve (market, curveId)
      val repCcy = #reportingCurrency pf
      val activeCache = case cache of SOME c => c | NONE => newCache ()
      val trades = #trades pf
    in
      if Vector.length trades = 0 then Money.zero repCcy
      else
        let
          val pfDeps =
            Vector.foldl (fn (tr, acc) => Money.unionIds (acc, tradeFullDeps (market, repCcy, tr)))
              Money.emptyIds trades
          val depSum = summarizeDeps (market, pfDeps)
          val fk = Money.RatePillar {curveId = curveId, tenor = "ALL"}
          val baseVal = #amount (#totalNpv (pricePortfolioCached activeCache method {market = market, fixings = fixings} pf))
        in
          if not (factorCanAffectDeps (market, depSum, fk)) then
            (bumpSaved (activeCache, 1); Money.zero repCcy)
          else
            let
              val (mUp, dirtyUp) = Market.applyBump (market, (fk, Market.ShiftAbsolute 1.0e~4))
              val vUp =
                if Money.disjointIds (dirtyUp, pfDeps) then
                  (bumpSaved (activeCache, 1); baseVal)
                else
                  #amount (#totalNpv (pricePortfolioCached activeCache method {market = mUp, fixings = fixings} pf))
              val pv01Val =
                case tryOpt (fn () => Market.applyBump (market, (fk, Market.ShiftAbsolute ~1.0e~4))) of
                  SOME (mDown, dirtyDown) =>
                    let
                      val vDown =
                        if Money.disjointIds (dirtyDown, pfDeps) then
                          (bumpSaved (activeCache, 1); baseVal)
                        else
                          #amount (#totalNpv (pricePortfolioCached activeCache method {market = mDown, fixings = fixings} pf))
                    in
                      0.5 * (vUp - vDown)
                    end
                | NONE => vUp - baseVal
            in
              Money.money (repCcy, pv01Val)
            end
        end
    end

  (* Economic tenor sorting: ON < TN < 1D < 1W < 1M < 3M < 6M < 1Y < 2Y < 5Y < 10Y < 30Y. *)
  fun parseTenorYears (s : string) : real option =
    let
      val u = String.map Char.toUpper s
      val n = String.size u
    in
      if n = 0 then NONE
      else if u = "ON" orelse u = "O/N" then SOME (1.0 / 365.0)
      else if u = "TN" orelse u = "T/N" then SOME (2.0 / 365.0)
      else if u = "SN" orelse u = "S/N" then SOME (3.0 / 365.0)
      else
        let
          val last = String.sub (u, n - 1)
          val pre = String.substring (u, 0, n - 1)
        in
          case last of
            #"D" => (case Real.fromString pre of SOME v => SOME (v / 365.0) | NONE => NONE)
          | #"W" => (case Real.fromString pre of SOME v => SOME (v / 52.0) | NONE => NONE)
          | #"M" => (case Real.fromString pre of SOME v => SOME (v / 12.0) | NONE => NONE)
          | #"Y" => (case Real.fromString pre of SOME v => SOME v | NONE => NONE)
          | _ => Real.fromString u
        end
    end

  fun compareTenorLabel (a : string, b : string) : order =
    case (parseTenorYears a, parseTenorYears b) of
      (SOME ta, SOME tb) =>
        (case Real.compare (ta, tb) of
           EQUAL => String.compare (a, b)
         | ord => ord)
    | (SOME _, NONE) => LESS
    | (NONE, SOME _) => GREATER
    | (NONE, NONE) => String.compare (a, b)

  fun parseStrikeOrder (s : string) : real option =
    let
      val u = String.map Char.toUpper s
    in
      if u = "10P" orelse u = "-10D" then SOME ~0.20
      else if u = "25P" orelse u = "-25D" then SOME ~0.10
      else if u = "ATM" then SOME 0.0
      else if u = "25C" orelse u = "25D" then SOME 0.10
      else if u = "10C" orelse u = "10D" then SOME 0.20
      else Real.fromString u
    end

  fun compareStrikeLabel (a : string, b : string) : order =
    case (parseStrikeOrder a, parseStrikeOrder b) of
      (SOME sa, SOME sb) =>
        (case Real.compare (sa, sb) of
           EQUAL => String.compare (a, b)
         | ord => ord)
    | (SOME _, NONE) => LESS
    | (NONE, SOME _) => GREATER
    | (NONE, NONE) => String.compare (a, b)

  fun dv01Ladder (risks : sensitivity vector, curveId : string) : (string * real) vector =
    let
      val sums =
        Vector.foldl (fn (s : sensitivity, acc) =>
          case (#measure s, #factor s) of
            (DeltaMeasure, Money.RatePillar {curveId = cid, tenor}) =>
              if cid = curveId andalso not (isParallelTag tenor) then
                let
                  val prev = case avlFind (String.compare, acc, tenor) of SOME v => v | NONE => 0.0
                in
                  avlInsert (String.compare, acc, tenor, prev + #value s)
                end
              else acc
          | _ => acc) (AvlEmpty : (string, real) avl) risks
      val sorted = mergeSort (fn ((t1, _), (t2, _)) => compareTenorLabel (t1, t2)) (avlToList sums)
    in
      Vector.fromList sorted
    end

  fun cs01Ladder (risks : sensitivity vector, entityId : string) : (string * real) vector =
    let
      val sums =
        Vector.foldl (fn (s : sensitivity, acc) =>
          case (#measure s, #factor s) of
            (DeltaMeasure, Money.CreditPillar {entityId = eid, tenor}) =>
              if eid = entityId andalso not (isParallelTag tenor) then
                let
                  val prev = case avlFind (String.compare, acc, tenor) of SOME v => v | NONE => 0.0
                in
                  avlInsert (String.compare, acc, tenor, prev + #value s)
                end
              else acc
          | _ => acc) (AvlEmpty : (string, real) avl) risks
      val sorted = mergeSort (fn ((t1, _), (t2, _)) => compareTenorLabel (t1, t2)) (avlToList sums)
    in
      Vector.fromList sorted
    end

  fun fxDeltaTable (risks : sensitivity vector) : {pair : string, delta : real} vector =
    let
      val sums =
        Vector.foldl (fn (s : sensitivity, acc) =>
          case (#measure s, #factor s) of
            (DeltaMeasure, Money.FxSpotFactor {base, quote}) =>
              let
                val pair = Money.currencyCode base ^ "/" ^ Money.currencyCode quote
                val prev = case avlFind (String.compare, acc, pair) of SOME v => v | NONE => 0.0
              in
                avlInsert (String.compare, acc, pair, prev + #value s)
              end
          | _ => acc) (AvlEmpty : (string, real) avl) risks
    in
      Vector.fromList (List.map (fn (p, d) => {pair = p, delta = d}) (avlToList sums))
    end

  fun eqGreeksTable (risks : sensitivity vector) : {ticker : string, delta : real, gamma : real, vega : real} vector =
    let
      (* First pass: collect explicit equity tickers from spot/dividend sensitivities. *)
      val knownTickers =
        Vector.foldl (fn (s : sensitivity, acc) =>
          case #factor s of
            Money.EquitySpotFactor {ticker} => avlInsert (String.compare, acc, ticker, ())
          | Money.DividendFactor {ticker} => avlInsert (String.compare, acc, ticker, ())
          | _ => acc) (AvlEmpty : (string, unit) avl) risks

      fun updateRow (m : (string, real * real * real) avl, tkr : string, dd : real, dg : real, dv : real) =
        let
          val (d0, g0, v0) =
            case avlFind (String.compare, m, tkr) of
              SOME row => row
            | NONE => (0.0, 0.0, 0.0)
        in
          avlInsert (String.compare, m, tkr, (d0 + dd, g0 + dg, v0 + dv))
        end

      val table =
        Vector.foldl (fn (s : sensitivity, acc) =>
          case (#measure s, #factor s) of
            (DeltaMeasure, Money.EquitySpotFactor {ticker}) => updateRow (acc, ticker, #value s, 0.0, 0.0)
          | (GammaMeasure, Money.EquitySpotFactor {ticker}) => updateRow (acc, ticker, 0.0, #value s, 0.0)
          | (VegaMeasure, Money.VolFactor {surfaceId, ...}) =>
              let
                val bkt = #bucket s
                val isKnown = Option.isSome (avlFind (String.compare, knownTickers, bkt))
                val isMappedEq = (#riskClass s = Money.EquityRisk) andalso (bkt <> surfaceId)
              in
                if isKnown orelse isMappedEq then updateRow (acc, bkt, 0.0, 0.0, #value s)
                else acc
              end
          | _ => acc) (AvlEmpty : (string, real * real * real) avl) risks
    in
      Vector.fromList (List.map (fn (tkr, (d, g, v)) =>
        {ticker = tkr, delta = d, gamma = g, vega = v}) (avlToList table))
    end

  fun vegaMatrix (risks : sensitivity vector, surfaceId : string) : {
        expiries : string vector,
        strikes : string vector,
        values : LinAlg.mat
      } =
    let
      fun cmpCell ((e1, k1), (e2, k2)) =
        case String.compare (e1, e2) of
          EQUAL => String.compare (k1, k2)
        | ord => ord

      val (expRaw, strRaw, cellMap) =
        Vector.foldl (fn (s : sensitivity, (es, ks, cm)) =>
          case (#measure s, #factor s) of
            (VegaMeasure, Money.VolFactor {surfaceId = sid, expiry, strikeOrDelta}) =>
              if sid = surfaceId then
                let
                  val prev = case avlFind (cmpCell, cm, (expiry, strikeOrDelta)) of SOME v => v | NONE => 0.0
                in
                  (expiry :: es, strikeOrDelta :: ks, avlInsert (cmpCell, cm, (expiry, strikeOrDelta), prev + #value s))
                end
              else (es, ks, cm)
          | _ => (es, ks, cm)) ([], [], AvlEmpty : (string * string, real) avl) risks

      val expVec = Vector.fromList (dedupSorted compareTenorLabel expRaw)
      val strVec = Vector.fromList (dedupSorted compareStrikeLabel strRaw)
      val nE = Vector.length expVec
      val nS = Vector.length strVec
      val mat =
        LinAlg.tabulate (nE, nS, fn (i, j) =>
          case avlFind (cmpCell, cellMap, (Vector.sub (expVec, i), Vector.sub (strVec, j))) of
            SOME v => v
          | NONE => 0.0)
    in
      {
        expiries = expVec,
        strikes = strVec,
        values = mat
      }
    end
end
