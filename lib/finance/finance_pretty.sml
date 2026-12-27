(* Pretty-printing documents and summaries for monetary values, term structures,
   volatility surfaces, market environments, contracts, instruments, and Monte Carlo
   scenario cubes in `lib/finance`.

   Implements: FINANCE_PRETTY *)
structure FinancePretty :> FINANCE_PRETTY =
struct
  type print_options = {
    precision : int,
    maxRows : int,
    maxWidth : int,
    showDetails : bool,
    ascii : bool
  }

  val defaultOptions : print_options = {
    precision = 4,
    maxRows = 12,
    maxWidth = 80,
    showDetails = true,
    ascii = false
  }

  fun sepStr (opts : print_options) : string =
    if #ascii opts then " | " else " \194\183 "

  fun fmtFixed (dec : int) (x : real) : string =
    if Real.isNan x then "nan"
    else if not (Real.isFinite x) then
      if x < 0.0 then "-inf" else "inf"
    else
      let
        val d = Int.max (0, Int.min (12, dec))
        val y = if Real.abs x < 0.5e~14 then 0.0 else x
        val s = Real.fmt (StringCvt.FIX (SOME d)) y
      in
        String.map (fn #"~" => #"-" | c => c) s
      end

  fun fmtDate (d : CivilDate.t) : string =
    CalendarFormat.toIsoDate d

  fun joinLines ([] : unit Pretty.doc list) : unit Pretty.doc = Pretty.empty
    | joinLines [d] = d
    | joinLines (d :: ds) = Pretty.concat [d, Pretty.hardline, joinLines ds]

  fun docCurrency (_ : print_options) (c : Money.currency) : unit Pretty.doc =
    Pretty.text (Money.currencyCode c)

  fun docAmount (opts : print_options) (a : Money.amount) : unit Pretty.doc =
    let
      val c = #currency a
      val mu = Money.minorUnits c
      val dec = Int.max (mu, Int.min (6, #precision opts))
    in
      Pretty.text (fmtFixed dec (#amount a) ^ " " ^ Money.currencyCode c)
    end

  fun docBag (opts : print_options) (b : Money.bag) : unit Pretty.doc =
    let
      val amts = Money.toAmounts b
    in
      if List.null amts then Pretty.text "MoneyBag(empty)"
      else
        let
          val cap = Int.max (1, #maxRows opts)
          val n = List.length amts
          val shown = List.take (amts, Int.min (cap, n))
          val parts = List.map (fn a => Money.formatAmount a) shown
          val tail = if n > cap then [", ... (" ^ Int.toString (n - cap) ^ " more)"] else []
        in
          Pretty.text ("MoneyBag(" ^ String.concatWith ", " parts ^ String.concat tail ^ ")")
        end
    end

  fun interpName (k : YieldCurve.interp_kind) : string =
    case k of
      YieldCurve.LogLinearDiscount => "LogLinearDiscount"
    | YieldCurve.MonotonePchipZero => "MonotonePchipZero"
    | YieldCurve.LogCubicDiscount => "LogCubicDiscount"

  fun docYieldCurve (opts : print_options) (yc : YieldCurve.t) : unit Pretty.doc =
    let
      val s = sepStr opts
      val pils = YieldCurve.pillars yc
      val np = Vector.length pils
      val hdr =
        Pretty.text (
          "YieldCurve \"" ^ YieldCurve.id yc ^ "\": "
          ^ Money.currencyCode (YieldCurve.currency yc)
          ^ s ^ "asOf=" ^ fmtDate (YieldCurve.asOf yc)
          ^ s ^ interpName (YieldCurve.interp yc)
          ^ s ^ Int.toString np ^ " pillar(s)")
      val detailLines =
        if not (#showDetails opts) orelse np = 0 orelse #maxRows opts <= 0 then []
        else
          let
            val cap = Int.min (#maxRows opts, np)
            val lines =
              List.tabulate (cap, fn i =>
                let
                  val (d, df) = Vector.sub (pils, i)
                  val t = YieldCurve.yearFrac (yc, d)
                  val z = YieldCurve.zeroRateAtTime (yc, t)
                in
                  Pretty.text (
                    "  " ^ fmtDate d
                    ^ " (t=" ^ fmtFixed 3 t ^ "y): df=" ^ fmtFixed (#precision opts) df
                    ^ ", z=" ^ fmtFixed (#precision opts) (z * 100.0) ^ "%")
                end)
          in
            if np > cap then
              lines @ [Pretty.text ("  ... (" ^ Int.toString (np - cap) ^ " more)")]
            else lines
          end
    in
      Pretty.group (joinLines (hdr :: detailLines))
    end

  fun docCreditCurve (opts : print_options) (cc : CreditCurve.t) : unit Pretty.doc =
    let
      val s = sepStr opts
      val ks = CreditCurve.knots cc
      val nk = Vector.length ks
      val hdr =
        Pretty.text (
          "CreditCurve \"" ^ CreditCurve.entityId cc ^ "\": "
          ^ Money.currencyCode (CreditCurve.currency cc)
          ^ s ^ "asOf=" ^ fmtDate (CreditCurve.asOf cc)
          ^ s ^ "R=" ^ fmtFixed 2 (CreditCurve.recoveryRate cc)
          ^ s ^ Int.toString nk ^ " knot(s)")
      val detailLines =
        if not (#showDetails opts) orelse nk = 0 orelse #maxRows opts <= 0 then []
        else
          let
            val cap = Int.min (#maxRows opts, nk)
            val lines =
              List.tabulate (cap, fn i =>
                let val (d, lam) = Vector.sub (ks, i)
                in
                  Pretty.text (
                    "  " ^ fmtDate d
                    ^ ": hazard=" ^ fmtFixed (#precision opts) (lam * 10000.0) ^ " bps")
                end)
          in
            if nk > cap then
              lines @ [Pretty.text ("  ... (" ^ Int.toString (nk - cap) ^ " more)")]
            else lines
          end
    in
      Pretty.group (joinLines (hdr :: detailLines))
    end

  fun quoteTypeName (q : VolSurface.vol_quote_type) : string =
    case q of
      VolSurface.LognormalBlack => "LognormalBlack"
    | VolSurface.NormalBachelier => "NormalBachelier"

  fun docVolSurface (opts : print_options) (vs : VolSurface.t) : unit Pretty.doc =
    let
      val s = sepStr opts
    in
      Pretty.text (
        "VolSurface \"" ^ VolSurface.id vs ^ "\": "
        ^ quoteTypeName (VolSurface.quoteType vs)
        ^ s ^ "asOf=" ^ fmtDate (VolSurface.asOf vs))
    end

  fun docMarket (opts : print_options) (m : Market.t) : unit Pretty.doc =
    let
      val s = sepStr opts
      val rfs = Market.riskFactors m
      val nRf = List.length rfs
      val fp = Market.fingerprint m
      val shortFp = if String.size fp > 12 then String.substring (fp, 0, 12) else fp
      val hdr =
        Pretty.text (
          "Market(asOf=" ^ fmtDate (Market.asOf m)
          ^ s ^ Int.toString nRf ^ " risk factor(s)"
          ^ s ^ "fp=" ^ shortFp ^ ")")
    in
      if not (#showDetails opts) orelse nRf = 0 orelse #maxRows opts <= 0 then hdr
      else
        let
          val cap = Int.min (#maxRows opts, nRf)
          val lines =
            List.map (fn rf => Pretty.text ("  " ^ Money.riskFactorToString rf))
              (List.take (rfs, cap))
          val tail =
            if nRf > cap then [Pretty.text ("  ... (" ^ Int.toString (nRf - cap) ^ " more)")]
            else []
        in
          Pretty.group (joinLines (hdr :: (lines @ tail)))
        end
    end

  fun docLegalBook (_ : print_options) (_ : Legal.book) : unit Pretty.doc =
    Pretty.text "Legal.book(<agreements>)"

  fun docContract (opts : print_options) (c : Contract.t) : unit Pretty.doc =
    let
      val s = sepStr opts
      val ccys = List.map Money.currencyCode (Contract.currencies c)
      val ccyStr = if List.null ccys then "none" else String.concatWith "," ccys
      val horStr =
        case Contract.horizon c of
          NONE => "undated"
        | SOME d => fmtDate d
    in
      Pretty.text (
        "Contract(nodes=" ^ Int.toString (Contract.nodeCount c)
        ^ s ^ "depth=" ^ Int.toString (Contract.depth c)
        ^ s ^ "ccys=[" ^ ccyStr ^ "]"
        ^ s ^ "horizon=" ^ horStr ^ ")")
    end

  fun callPutStr Instrument.Call = "Call"
    | callPutStr Instrument.Put = "Put"

  fun docInstrument (opts : print_options) (inst : Instrument.t) : unit Pretty.doc =
    let
      val s = sepStr opts
      val matStr = fmtDate (Instrument.maturity inst)
      val dec = #precision opts
      val body =
        case inst of
          Instrument.Cash {currency, amount, settlementDate} =>
            "Cash(" ^ fmtFixed dec amount ^ " " ^ Money.currencyCode currency
            ^ ", settle=" ^ fmtDate settlementDate ^ ")"
        | Instrument.FxForward {baseCcy, quoteCcy, notionalBase, strike, deliveryDate, ...} =>
            "FxForward(" ^ Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
            ^ s ^ "N=" ^ fmtFixed dec notionalBase
            ^ s ^ "K=" ^ fmtFixed dec strike
            ^ s ^ "deliv=" ^ fmtDate deliveryDate ^ ")"
        | Instrument.FxSwap {baseCcy, quoteCcy, notionalBase, nearDate, farDate, ...} =>
            "FxSwap(" ^ Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
            ^ s ^ "N=" ^ fmtFixed dec notionalBase
            ^ s ^ fmtDate nearDate ^ ".." ^ fmtDate farDate ^ ")"
        | Instrument.FxOption {baseCcy, quoteCcy, optionKind, notionalBase, strike, expiryDate, ...} =>
            "FxOption(" ^ callPutStr optionKind ^ " "
            ^ Money.currencyCode baseCcy ^ "/" ^ Money.currencyCode quoteCcy
            ^ s ^ "N=" ^ fmtFixed dec notionalBase
            ^ s ^ "K=" ^ fmtFixed dec strike
            ^ s ^ "exp=" ^ fmtDate expiryDate ^ ")"
        | Instrument.EquitySpot {ticker, shares} =>
            "EquitySpot(" ^ ticker ^ s ^ "shares=" ^ fmtFixed dec shares ^ ")"
        | Instrument.EquityOption {ticker, optionKind, contracts, strike, expiryDate, ...} =>
            "EquityOption(" ^ ticker ^ " " ^ callPutStr optionKind
            ^ s ^ "qty=" ^ fmtFixed dec contracts
            ^ s ^ "K=" ^ fmtFixed dec strike
            ^ s ^ "exp=" ^ fmtDate expiryDate ^ ")"
        | Instrument.EquityBasketOption {tickers, optionKind, currency, notional, strike, expiryDate, ...} =>
            "EquityBasketOption(" ^ Int.toString (Vector.length tickers) ^ " names "
            ^ callPutStr optionKind ^ " " ^ Money.currencyCode currency
            ^ s ^ "N=" ^ fmtFixed dec notional
            ^ s ^ "K=" ^ fmtFixed dec strike
            ^ s ^ "exp=" ^ fmtDate expiryDate ^ ")"
        | Instrument.Bond {currency, notional, maturityDate, ...} =>
            "Bond(" ^ Money.currencyCode currency
            ^ s ^ "N=" ^ fmtFixed dec notional
            ^ s ^ "mat=" ^ fmtDate maturityDate ^ ")"
        | Instrument.InterestRateSwap {currency, side, notional, fixedRate, ...} =>
            let
              val sideStr = case side of Instrument.PayFixed => "PayFixed" | Instrument.ReceiveFixed => "ReceiveFixed"
            in
              "InterestRateSwap(" ^ Money.currencyCode currency ^ " " ^ sideStr
              ^ s ^ "N=" ^ fmtFixed dec notional
              ^ s ^ "K=" ^ fmtFixed dec (fixedRate * 100.0) ^ "%"
              ^ s ^ "mat=" ^ matStr ^ ")"
            end
        | Instrument.Swaption {optionSide, expiryDate, underlyingSwap, ...} =>
            let
              val sideStr = case optionSide of Instrument.PayFixed => "Payer" | Instrument.ReceiveFixed => "Receiver"
            in
              "Swaption(" ^ sideStr ^ " " ^ Money.currencyCode (#currency underlyingSwap)
              ^ s ^ "exp=" ^ fmtDate expiryDate
              ^ s ^ "swapMat=" ^ matStr ^ ")"
            end
        | Instrument.CapFloor {currency, kind, notional, strikeRate, ...} =>
            let
              val kindStr = case kind of Instrument.Cap => "Cap" | Instrument.Floor => "Floor"
            in
              "CapFloor(" ^ kindStr ^ " " ^ Money.currencyCode currency
              ^ s ^ "N=" ^ fmtFixed dec notional
              ^ s ^ "K=" ^ fmtFixed dec (strikeRate * 100.0) ^ "%"
              ^ s ^ "mat=" ^ matStr ^ ")"
            end
        | Instrument.CreditDefaultSwap {referenceEntityId, currency, side, notional, runningCouponBps, ...} =>
            let
              val sideStr = case side of Instrument.ProtectionBuyer => "Buyer" | Instrument.ProtectionSeller => "Seller"
            in
              "CDS(" ^ referenceEntityId ^ " " ^ sideStr ^ " " ^ Money.currencyCode currency
              ^ s ^ "N=" ^ fmtFixed dec notional
              ^ s ^ fmtFixed 1 runningCouponBps ^ " bps"
              ^ s ^ "mat=" ^ matStr ^ ")"
            end
        | Instrument.CustomContract {label, reportingCcy, ...} =>
            "CustomContract(\"" ^ label ^ "\""
            ^ s ^ Money.currencyCode reportingCcy
            ^ s ^ "mat=" ^ matStr ^ ")"
    in
      Pretty.text body
    end

  fun docScenarioCube (opts : print_options) (cube : MonteCarlo.scenario_cube) : unit Pretty.doc =
    let
      val s = sepStr opts
      val ds = MonteCarlo.cubeDates cube
      val nSteps = Vector.length ds
      val nPaths = MonteCarlo.cubePaths cube
      val span =
        if nSteps = 0 then "empty"
        else fmtDate (Vector.sub (ds, 0)) ^ ".." ^ fmtDate (Vector.sub (ds, nSteps - 1))
    in
      Pretty.text (
        "ScenarioCube(paths=" ^ Int.toString nPaths
        ^ s ^ "steps=" ^ Int.toString nSteps
        ^ s ^ "grid=" ^ span ^ ")")
    end

  fun render (width : int) (doc : unit Pretty.doc) : string =
    Pretty.render (Int.max (20, width)) doc
end
