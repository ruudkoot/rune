(* Standalone Rune-only example: Multi-currency, multi-asset portfolio across
   enforceable ISDA Master Agreements and a two-way 10-day MPoR CSA, joint
   FullLinearXva exposure profiles (EPE/EffEPE/PFE/ENE & CSA collateral),
   pre-deal incrementalXva hedge netting benefit, and dependency-filtered
   incremental Risk.valuation_cache GIRR DV01 and Fair-Value/CVA CS01 ladders
   composed into a 2x2 publication figure via lib/plot + PlotCalendar ->
   PNG / SVG 2 / PDF 2.0.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure PortfolioXvaAndRiskExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("portfolio_xva_and_risk failed: " ^ msg)

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun ymd (y : int, m : int, d : int) : CivilDate.t =
    CivilDate.fromYmd {year = y, month = m, day = d}

  fun fmtFix (n : int, x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME n)) (~x)
    else Real.fmt (StringCvt.FIX (SOME n)) x

  fun fmt2 (x : real) : string = fmtFix (2, x)

  fun hasBytesPrefix (v : Word8Vector.vector, expected : Word8.word list) : bool =
    let
      fun lp (_, []) = true
        | lp (i, w :: rest) =
            i < Word8Vector.length v
            andalso Word8Vector.sub (v, i) = w
            andalso lp (i + 1, rest)
    in
      lp (0, expected)
    end

  fun hasAsciiPrefix (v : Word8Vector.vector, s : string) : bool =
    let
      val n = String.size s
      fun lp i =
        if i >= n then true
        else Word8.toInt (Word8Vector.sub (v, i)) = Char.ord (String.sub (s, i))
             andalso lp (i + 1)
    in
      Word8Vector.length v >= n andalso lp 0
    end

  fun imageLumaVariance (img : Image.t) : real =
    let
      val w = Image.width img
      val h = Image.height img
      val stepX = Int.max (1, w div 80)
      val stepY = Int.max (1, h div 60)
      fun scanY (y, n, s1, s2) =
        if y >= h then (n, s1, s2)
        else
          let
            fun scanX (x, cn, cs1, cs2) =
              if x >= w then (cn, cs1, cs2)
              else
                let
                  val (r, g, b, _) = Image.getRgba8 (img, x, y)
                  val luma =
                    0.299 * Real.fromInt (Word8.toInt r)
                    + 0.587 * Real.fromInt (Word8.toInt g)
                    + 0.114 * Real.fromInt (Word8.toInt b)
                in
                  scanX (x + stepX, cn + 1, cs1 + luma, cs2 + luma * luma)
                end
            val (n1, s1', s2') = scanX (0, n, s1, s2)
          in
            scanY (y + stepY, n1, s1', s2')
          end
      val (cnt, sum1, sum2) = scanY (0, 0, 0.0, 0.0)
    in
      if cnt < 2 then 0.0
      else
        let val mu = sum1 / Real.fromInt cnt
        in Real.max (0.0, sum2 / Real.fromInt cnt - mu * mu) end
    end

  fun readAllBytes (path : string) : Word8Vector.vector option =
    let
      val ins = BinIO.openIn path
      fun lp acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else lp (chunk :: acc)
        end
      val bytes = lp [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      SOME bytes
    end
    handle IO.Io _ => NONE

  fun writeBytes (path : string, bytes : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, bytes); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun loadPublicationBook () : FontBook.t * bool =
    let
      val paths = [
        "/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf"
      ]
      fun addIf (p, b) =
        case readAllBytes p of
          NONE => b
        | SOME bytes =>
            (FontBook.addFontBytes (b, bytes)
             handle OpenType.OpenTypeError _ => b)
      val book = List.foldl addIf (FontBook.default ()) paths
      val hasLm =
        List.exists (fn fi => String.isPrefix "Latin Modern" (#family fi)) (FontBook.faces book)
    in
      (book, hasLm)
    end

  fun memberInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueSvgTagIds (sc : Draw.scene) : Draw.scene =
    let
      val seen : int list ref = ref []
      val nextFrag = ref 100000
      fun freshId (orig : int) : int =
        if not (memberInt (orig, !seen)) then
          (seen := orig :: !seen; orig)
        else
          let val k = !nextFrag in nextFrag := k + 1; k end
      fun walk (n : Draw.node) : Draw.node =
        case n of
          Draw.Tagged {id, role, child} =>
            Draw.Tagged {id = freshId id, role = role, child = walk child}
        | Draw.Group ns => Draw.Group (List.map walk ns)
        | Draw.Transform (m, c) => Draw.Transform (m, walk c)
        | Draw.Clip {contours, rule, child} =>
            Draw.Clip {contours = contours, rule = rule, child = walk child}
        | Draw.Mask {mode, mask, child} =>
            Draw.Mask {mode = mode, mask = walk mask, child = walk child}
        | Draw.Opacity (a, c) => Draw.Opacity (a, walk c)
        | Draw.Blend (bm, c) => Draw.Blend (bm, walk c)
        | Draw.DropShadow {dxPt, dyPt, blurRadiusPt, color, child} =>
            Draw.DropShadow {
              dxPt = dxPt, dyPt = dyPt, blurRadiusPt = blurRadiusPt,
              color = color, child = walk child
            }
        | leaf => leaf
    in
      {
        widthPt = #widthPt sc,
        heightPt = #heightPt sc,
        background = #background sc,
        root = walk (#root sc)
      }
    end

  fun makeSchedule (eff : CivilDate.t, term : CivilDate.t, ten : BusinessCalendar.tenor, cal : BusinessCalendar.t)
      : BusinessCalendar.schedule_spec = {
    effective = eff,
    termination = term,
    tenor = ten,
    calendar = cal,
    roll = BusinessCalendar.ModifiedFollowing,
    stub = BusinessCalendar.ShortFront,
    endOfMonth = false,
    maxPeriods = 200
  }

  fun makeSwap (
      m : Market.t,
      ccy : Money.currency,
      discId : string,
      projId : string,
      fixTenor : BusinessCalendar.tenor,
      fltTenor : BusinessCalendar.tenor,
      fixDc : BusinessCalendar.day_count,
      fltDc : BusinessCalendar.day_count,
      cal : BusinessCalendar.t,
      asOf : CivilDate.t,
      mat : CivilDate.t,
      notional : real,
      side : Instrument.pay_receive,
      rateOffset : real
    ) : Instrument.t =
    let
      val fixSched = makeSchedule (asOf, mat, fixTenor, cal)
      val fltSched = makeSchedule (asOf, mat, fltTenor, cal)
      val probe = Instrument.InterestRateSwap {
        currency = ccy, side = side, notional = notional, notionalSchedule = NONE,
        fixedRate = 0.04, fixedSchedule = fixSched, fixedDayCount = fixDc,
        floatSchedule = fltSched, floatDayCount = fltDc,
        discountCurveId = discId, projectionCurveId = projId,
        fixingIndexId = projId, floatSpreadBps = 0.0
      }
      val parR = #parRate (Pricing.swapMetrics {market = m, fixings = Market.emptyFixings} probe)
    in
      Instrument.InterestRateSwap {
        currency = ccy, side = side, notional = notional, notionalSchedule = NONE,
        fixedRate = parR + rateOffset, fixedSchedule = fixSched, fixedDayCount = fixDc,
        floatSchedule = fltSched, floatDayCount = fltDc,
        discountCurveId = discId, projectionCurveId = projId,
        fixingIndexId = projId, floatSpreadBps = 0.0
      }
    end

  fun lookupLadder (ladder : (string * real) vector, key : string) : real =
    let
      val n = Vector.length ladder
      fun lp i =
        if i >= n then 0.0
        else
          let val (k, v) = Vector.sub (ladder, i)
          in if k = key then v else lp (i + 1) end
    in
      lp 0
    end

  fun runExample (outOpt : string option) : unit =
    let
      val (book, hasLm) = loadPublicationBook ()
      val baseTheme = PlotTheme.publication
      val base0 = #base baseTheme
      val customBase : VizTheme.t = {
        name = #name base0,
        background = #background base0,
        surface = #surface base0,
        foreground = #foreground base0,
        mutedForeground = #mutedForeground base0,
        borderColor = #borderColor base0,
        typeface = #typeface base0,
        titleSizePt = 10.0,
        subtitleSizePt = #subtitleSizePt base0,
        labelSizePt = #labelSizePt base0,
        smallSizePt = #smallSizePt base0,
        palette = #palette base0,
        colormap = #colormap base0,
        divergingColormap = #divergingColormap base0
      }
      val theme : PlotTheme.t = {
        base = customBase,
        widthPt = 385.0,
        heightPt = 235.0,
        panelBackground = #panelBackground baseTheme,
        gridColor = #gridColor baseTheme,
        minorGridColor = #minorGridColor baseTheme,
        showMajorGrid = true,
        showMinorGrid = false,
        showTopRightSpines = false,
        axisLabelSizePt = 8.2,
        tickLabelSizePt = 7.2,
        legendSizePt = 7.0,
        lineWidthPt = 1.4
      }

      val asOf = ymd (2026, 1, 5)
      val d6m = ymd (2026, 7, 6)
      val d1y = ymd (2027, 1, 5)
      val d18m = ymd (2027, 7, 5)
      val d3y = ymd (2029, 1, 5)
      val d4y = ymd (2030, 1, 5)
      val d5y = ymd (2031, 1, 5)
      val {market, fixings, ...} = SyntheticMarket.standardMultiCurrency asOf (Random.fromSeed 0w20260305)

      (* ---- 1. Point-in-Time Legal Agreements (ISDA 2002 + Two-Way 10d MPoR CSA, ISDA 1992) ---- *)
      val effLegal = ymd (2020, 1, 1)
      val lb0 = Legal.emptyBook
      val lb1 = Legal.withParty (lb0, {
        id = "US", name = "Rune Bank", creditCurveId = "RUNE-BANK",
        fundingSpreadPosBps = 50.0, fundingSpreadNegBps = 35.0, rating = SOME "AA"
      })
      val lb2 = Legal.withParty (lb1, {
        id = "ACME", name = "Acme Corp", creditCurveId = "ACME-CORP",
        fundingSpreadPosBps = 135.0, fundingSpreadNegBps = 100.0, rating = SOME "BBB"
      })
      val lb3 = Legal.withParty (lb2, {
        id = "EUROFIN", name = "EuroFin SA", creditCurveId = "EURO-FIN",
        fundingSpreadPosBps = 85.0, fundingSpreadNegBps = 65.0, rating = SOME "A"
      })
      val lb4 = Legal.withMasterAgreement (lb3, {
        id = "ISDA-ACME-2002", version = Legal.Isda2002,
        partyA = "US", partyB = "ACME",
        effectiveDate = effLegal, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })
      val lb5 = Legal.withCsa (lb4, {
        id = "CSA-ACME-MPOR10", masterAgreementId = "ISDA-ACME-2002",
        effectiveDate = effLegal, terminationDate = NONE,
        baseCurrency = Money.usd, collateralCurveId = "USD-LIBOR3M",
        postingDirection = Legal.TwoWay,
        thresholdCpty = 250000.0, thresholdOwn = 250000.0,
        mtaCpty = 25000.0, mtaOwn = 25000.0,
        independentAmount = 0.0, marginPeriodOfRiskDays = 10,
        marginCalendar = BusinessCalendar.usFederal, eligibleProducts = NONE
      })
      val legalBook = Legal.withMasterAgreement (lb5, {
        id = "ISDA-EUROFIN-1992", version = Legal.Isda1992,
        partyA = "US", partyB = "EUROFIN",
        effectiveDate = effLegal, terminationDate = NONE,
        closeOutNettingEnforceable = true, eligibleProducts = NONE
      })

      (* ---- 2. Multi-Currency, Multi-Asset Portfolio Across 2 Counterparties ---- *)
      val usdSwap5y = makeSwap (
        market, Money.usd, "USD-SOFR", "USD-SOFR",
        BusinessCalendar.TenorYears 1, BusinessCalendar.TenorMonths 6,
        BusinessCalendar.Act360, BusinessCalendar.Act360,
        BusinessCalendar.usFederal, asOf, d5y, 15000000.0, Instrument.PayFixed, ~0.0010
      )
      val eurSwap3y = makeSwap (
        market, Money.eur, "EUR-ESTR", "EUR-ESTR",
        BusinessCalendar.TenorYears 1, BusinessCalendar.TenorMonths 6,
        BusinessCalendar.Act360, BusinessCalendar.Act360,
        BusinessCalendar.target2, asOf, d3y, 8000000.0, Instrument.ReceiveFixed, 0.0005
      )
      val gbpSwap4y = makeSwap (
        market, Money.gbp, "GBP-SONIA", "GBP-SONIA",
        BusinessCalendar.TenorYears 1, BusinessCalendar.TenorMonths 6,
        BusinessCalendar.Act365Fixed, BusinessCalendar.Act365Fixed,
        BusinessCalendar.ukLondon, asOf, d4y, 6000000.0, Instrument.PayFixed, 0.0
      )
      val fxFwd18m = Instrument.FxForward {
        baseCcy = Money.eur, quoteCcy = Money.usd,
        notionalBase = 4000000.0,
        strike = Market.fxForward (market, Money.eur, Money.usd, d18m) - 0.006,
        deliveryDate = d18m, settlementCcy = NONE
      }
      val eqOptSpx = Instrument.EquityOption {
        ticker = "SPX", optionKind = Instrument.Call,
        exercise = Instrument.EuropeanExercise, barrier = NONE, asian = NONE,
        contracts = 12.0, strike = 5450.0, expiryDate = d1y, settlementDate = d1y
      }
      val bondAcme3y = Instrument.Bond {
        currency = Money.usd, notional = 700000.0, issueDate = asOf, maturityDate = d3y,
        discountCurveId = "USD-SOFR", issuerEntityId = SOME "ACME-CORP",
        coupon = Instrument.FixedCouponBond {
          couponRate = 0.055,
          schedule = makeSchedule (asOf, d3y, BusinessCalendar.TenorMonths 6, BusinessCalendar.usFederal),
          dayCount = BusinessCalendar.Thirty360Us
        }
      }
      val cdsAcme5y = Instrument.CreditDefaultSwap {
        referenceEntityId = "ACME-CORP", currency = Money.usd,
        side = Instrument.ProtectionBuyer, notional = 500000.0,
        runningCouponBps = 100.0,
        schedule = makeSchedule (asOf, d5y, BusinessCalendar.TenorMonths 3, BusinessCalendar.usFederal),
        dayCount = BusinessCalendar.Act360,
        discountCurveId = "USD-SOFR",
        upfrontAmount = 0.0, upfrontDate = NONE, accruedOnDefault = true
      }
      val customUkx = Instrument.CustomContract {
        label = "UKX-6M-CALL-CUSTOM", productClass = Legal.EquityProduct, reportingCcy = Money.gbp,
        contract = Contract.europeanCall {
          expiry = d6m, settlement = d6m, currency = Money.gbp,
          notional = 5.0, underlying = Contract.EquitySpotObs "UKX", strike = 8300.0
        }
      }

      val portfolio : Instrument.portfolio = {
        id = "MULTI-ASSET-XVA",
        ourParty = "US",
        reportingCurrency = Money.usd,
        trades = Vector.fromList [
          {id = "TR-USD-IRS5Y", instrument = usdSwap5y, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10", book = SOME "RATES"},
          {id = "TR-EUR-IRS3Y", instrument = eurSwap3y, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10", book = SOME "RATES"},
          {id = "TR-FX-FWD18M", instrument = fxFwd18m, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10", book = SOME "FX"},
          {id = "TR-EQ-SPX1Y", instrument = eqOptSpx, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10", book = SOME "EQ"},
          {id = "TR-BOND-ACME3Y", instrument = bondAcme3y, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10", book = SOME "CREDIT"},
          {id = "TR-CDS-ACME5Y", instrument = cdsAcme5y, ourParty = "US", counterparty = "ACME",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10", book = SOME "CREDIT"},
          {id = "TR-GBP-IRS4Y", instrument = gbpSwap4y, ourParty = "US", counterparty = "EUROFIN",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-EUROFIN-1992", csaId = NONE, book = SOME "RATES"},
          {id = "TR-CUST-UKX", instrument = customUkx, ourParty = "US", counterparty = "EUROFIN",
           tradeDate = asOf, masterAgreementId = SOME "ISDA-EUROFIN-1992", csaId = NONE, book = SOME "EXOTICS"}
        ]
      }
      val () = Instrument.validatePortfolio portfolio

      (* ---- 3. FullLinearXva Valuation & Pre-Deal Incremental Hedge XVA ---- *)
      val fastModel : MonteCarlo.model_spec = {
        defaultHw1f = #defaultHw1f MonteCarlo.defaultModelSpec,
        currencyHw1f = [],
        equityModels = [],
        lsmPolynomialDegree = 2
      }
      val xvaCfg : Xva.config = {
        mode = Xva.FullLinearXva,
        mc = {
          numPaths = 384,
          antithetic = true,
          seed = 0w20260306,
          timeGrid = NONE,
          maxStepsPerYear = 5,
          model = fastModel
        },
        pfeQuantile1 = 0.95,
        pfeQuantile2 = 0.99,
        mvaInitialMarginQuantile = 0.99,
        wrongWayCorrelation = false
      }
      val xvaRep = Xva.valuePortfolioXva xvaCfg {
        market = market, fixings = fixings, legalBook = legalBook
      } portfolio
      val tots = #totals xvaRep
      val () = need (Vector.length (#nettingSets xvaRep) = 2
                     andalso #cva tots < 0.0
                     andalso #dva tots >= 0.0
                     andalso #collateralizedEpePeak xvaRep < #nettedUncollateralizedEpePeak xvaRep
                     andalso approx (1.0e~6, #adjustedValue tots, #baseFairValue tots + #totalXva tots),
                     "portfolio XVA invariants failed")

      (* Pre-deal marginal XVA of an offsetting 5Y USD Receive-Fixed hedge swap with ACME *)
      val hedgeSwap = makeSwap (
        market, Money.usd, "USD-SOFR", "USD-SOFR",
        BusinessCalendar.TenorYears 1, BusinessCalendar.TenorMonths 6,
        BusinessCalendar.Act360, BusinessCalendar.Act360,
        BusinessCalendar.usFederal, asOf, d5y, 14000000.0, Instrument.ReceiveFixed, 0.0
      )
      val hedgeTrade : Instrument.trade = {
        id = "TR-HEDGE-IRS5Y", instrument = hedgeSwap, ourParty = "US", counterparty = "ACME",
        tradeDate = asOf, masterAgreementId = SOME "ISDA-ACME-2002", csaId = SOME "CSA-ACME-MPOR10",
        book = SOME "HEDGE"
      }
      val incRes = Xva.incrementalXva xvaCfg {
        market = market, fixings = fixings, legalBook = legalBook,
        existingPortfolio = portfolio, candidateTrade = hedgeTrade
      }
      val () = need (#cva (#marginalXva incRes) > #cva (#standaloneXva incRes),
                     "offsetting hedge trade did not exhibit netting benefit in incrementalXva")

      (* Locate ACME CSA netting set report for Panel 1 *)
      val acmeNsOpt =
        let
          val nss = #nettingSets xvaRep
          val n = Vector.length nss
          fun lp i =
            if i >= n then NONE
            else
              let val r = Vector.sub (nss, i)
              in if #counterparty (#nettingSet r) = "ACME" then SOME r else lp (i + 1) end
        in lp 0 end
      val acmeNs =
        case acmeNsOpt of
          SOME r => r
        | NONE => raise Fail "ACME netting set missing"

      (* ---- 4. Dependency-Filtered Incremental Fair Value & XVA Sensitivities ---- *)
      val riskCache = Risk.newCache ()
      val fastBumps : Risk.bump_config = {
        scheme = Risk.ForwardDiff,
        rateBumpBps = 1.0,
        creditBumpBps = 1.0,
        fxSpotPct = 0.01,
        equitySpotPct = 0.01,
        volShiftAbs = 0.01,
        correlationShift = 0.01,
        thetaDays = 0
      }

      val irTenors = ["6M", "1Y", "2Y", "3Y", "5Y"]
      val irFactors =
        List.map (fn t => Money.RatePillar {curveId = "USD-SOFR", tenor = t}) irTenors
        @ List.map (fn t => Money.RatePillar {curveId = "EUR-ESTR", tenor = t}) irTenors
        @ [Money.RatePillar {curveId = "JPY-TONA", tenor = "5Y"},
           Money.RatePillar {curveId = "JPY-TONA", tenor = "10Y"}]
      val fvIrRisks = Risk.fairValueSensitivities {
        cache = SOME riskCache,
        method = Pricing.AutoMethod,
        bumps = fastBumps,
        factors = SOME irFactors
      } {market = market, fixings = fixings} portfolio

      val usdDv01 = Risk.dv01Ladder (fvIrRisks, "USD-SOFR")
      val eurDv01 = Risk.dv01Ladder (fvIrRisks, "EUR-ESTR")

      val cdsTenors = ["1Y", "3Y", "5Y", "7Y", "10Y"]
      val cdsFactors = List.map (fn t => Money.CreditPillar {entityId = "ACME-CORP", tenor = t}) cdsTenors
      val xvaSensCfg : Xva.config = {
        mode = Xva.FullLinearXva,
        mc = {
          numPaths = 96,
          antithetic = true,
          seed = 0w20260306,
          timeGrid = NONE,
          maxStepsPerYear = 2,
          model = fastModel
        },
        pfeQuantile1 = 0.95,
        pfeQuantile2 = 0.99,
        mvaInitialMarginQuantile = 0.99,
        wrongWayCorrelation = false
      }
      val xvaCreditSens = Risk.xvaSensitivities {
        cache = SOME riskCache,
        xvaConfig = xvaSensCfg,
        bumps = fastBumps,
        factors = SOME cdsFactors
      } {market = market, fixings = fixings, legalBook = legalBook} portfolio

      val fvCs01 = Risk.cs01Ladder (#fairValueRisks xvaCreditSens, "ACME-CORP")
      val cvaCs01 = Risk.cs01Ladder (#cvaRisks xvaCreditSens, "ACME-CORP")
      val totXvaCs01 = Risk.cs01Ladder (#totalXvaRisks xvaCreditSens, "ACME-CORP")
      val cStats = Risk.cacheStats riskCache
      val () = need (#tradeHits cStats > 0 andalso #curveRebuildsSaved cStats > 0
                     andalso Vector.length usdDv01 >= 5
                     andalso Vector.length cvaCs01 = 5,
                     "incremental Risk valuation_cache or risk ladder verification failed")

      val cBlue = Vector.sub (ColorPalette.okabeIto, 4)
      val cSky = Vector.sub (ColorPalette.okabeIto, 1)
      val cGreen = Vector.sub (ColorPalette.okabeIto, 2)
      val cVerm = Vector.sub (ColorPalette.okabeIto, 5)
      val cOrange = Vector.sub (ColorPalette.okabeIto, 0)
      val cPurple = Vector.sub (ColorPalette.okabeIto, 6)
      val cGray = Color.fromRgb8 (100, 116, 139)

      (* ---- 5. Panel 1: Netting-Set Exposure Profile Over Calendar Time ---- *)
      val uncolProf = #uncollateralizedProfile acmeNs
      val colProf = #collateralizedProfile acmeNs
      val pDates = #dates uncolProf
      val nProf = Vector.length pDates
      val expAx = PlotCalendar.dateAxis {
        system = CalendarSystem.Gregorian,
        locale = CalendarFormat.enUsLocale,
        first = Vector.sub (pDates, 0),
        last = Vector.sub (pDates, nProf - 1),
        targetTicks = 5
      }
      fun toSeriesK (vs : real vector, sign : real) : real CalendarSeries.timed vector =
        Vector.tabulate (nProf, fn i =>
          {date = Vector.sub (pDates, i), value = sign * Vector.sub (vs, i) / 1000.0})

      val panel1 =
        Plot.single (
          PlotCalendar.applyDateXAxis expAx (
            Plot.withTheme theme (
              Plot.withTitle "ACME Netting-Set Exposure Profile" (
                Plot.withSubtitle "ISDA 2002 + Two-Way 10d MPoR CSA (USD k)" (
                  Plot.withYLabel "Exposure (USD k)" (
                    Plot.withLegend Plot.LegendOutsideRight (
                      Plot.plot2d [
                        Plot.withColor cGray (Plot.withLineWidth 0.8 (Plot.hline 0.0)),
                        Plot.withLabel "99% PFE" (
                          Plot.withColor cOrange (Plot.withLineWidth 1.4 (Plot.withDash [4.0, 2.5] (PlotCalendar.timeSeries2d expAx (toSeriesK (#pfe2 uncolProf, 1.0)))))),
                        Plot.withLabel "95% PFE" (
                          Plot.withColor cSky (Plot.withLineWidth 1.5 (PlotCalendar.timeSeries2d expAx (toSeriesK (#pfe1 uncolProf, 1.0))))),
                        Plot.withLabel "Eff. EPE" (
                          Plot.withColor cPurple (Plot.withLineWidth 1.4 (Plot.withDash [2.0, 2.0] (PlotCalendar.timeSeries2d expAx (toSeriesK (#effectiveEpe uncolProf, 1.0)))))),
                        Plot.withLabel "Uncoll EPE" (
                          Plot.withColor cBlue (Plot.withLineWidth 1.9 (PlotCalendar.timeSeries2d expAx (toSeriesK (#epe uncolProf, 1.0))))),
                        Plot.withLabel "CSA EPE" (
                          Plot.withColor cGreen (Plot.withLineWidth 1.9 (PlotCalendar.timeSeries2d expAx (toSeriesK (#epe colProf, 1.0))))),
                        Plot.withLabel "-ENE" (
                          Plot.withColor cVerm (Plot.withLineWidth 1.6 (PlotCalendar.timeSeries2d expAx (toSeriesK (#ene uncolProf, ~1.0)))))
                      ])))))))

      (* ---- 6. Panel 2: Portfolio XVA Component Breakdown & Pre-Deal Hedge Comparison ---- *)
      val marg = #marginalXva incRes
      val xvaCompGroups : (string * (string * real) list) list = [
        ("CVA", [("Base", #cva tots / 1000.0), ("+Hedge", (#cva tots + #cva marg) / 1000.0)]),
        ("DVA", [("Base", #dva tots / 1000.0), ("+Hedge", (#dva tots + #dva marg) / 1000.0)]),
        ("FCA", [("Base", #fca tots / 1000.0), ("+Hedge", (#fca tots + #fca marg) / 1000.0)]),
        ("FBA", [("Base", #fba tots / 1000.0), ("+Hedge", (#fba tots + #fba marg) / 1000.0)]),
        ("ColVA", [("Base", #colva tots / 1000.0), ("+Hedge", (#colva tots + #colva marg) / 1000.0)]),
        ("MVA", [("Base", #mva tots / 1000.0), ("+Hedge", (#mva tots + #mva marg) / 1000.0)]),
        ("TotXVA", [("Base", #totalXva tots / 1000.0), ("+Hedge", (#totalXva tots + #totalXva marg) / 1000.0)])
      ]

      val panel2 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Portfolio XVA & Pre-Deal Hedge" (
              Plot.withSubtitle ("FV=" ^ fmt2 (#baseFairValue tots / 1000.0) ^
                                 "k | Adj=" ^ fmt2 (#adjustedValue tots / 1000.0) ^ "k USD") (
                Plot.withYLabel "Adjustment (USD k)" (
                  Plot.withLegend Plot.LegendOutsideRight (
                    Plot.plot2d [
                      Plot.withColor cGray (Plot.withLineWidth 0.8 (Plot.hline 0.0)),
                      Plot.groupedBar xvaCompGroups
                    ]))))))

      (* ---- 7. Panel 3: Key-Rate GIRR DV01 Ladder (USD-SOFR vs EUR-ESTR) ---- *)
      val dv01ShowTenors = ["6M", "1Y", "2Y", "3Y", "5Y"]
      val dv01Groups = List.map (fn t =>
        (t, [
          ("USD-SOFR", lookupLadder (usdDv01, t)),
          ("EUR-ESTR", lookupLadder (eurDv01, t))
        ])) dv01ShowTenors

      val panel3 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "Key-Rate GIRR DV01 Ladder" (
              Plot.withSubtitle "Incremental Cache: USD-SOFR vs. EUR-ESTR" (
                Plot.withXLabel "Curve Pillar Tenor" (
                  Plot.withYLabel "DV01 (USD / bp)" (
                    Plot.withLegend Plot.LegendOutsideRight (
                      Plot.plot2d [
                        Plot.withColor cGray (Plot.withLineWidth 0.8 (Plot.hline 0.0)),
                        Plot.groupedBar dv01Groups
                      ])))))))

      (* ---- 8. Panel 4: Counterparty Credit CS01 Ladder (Fair Value, CVA, Total XVA) ---- *)
      val cs01Groups = List.map (fn t =>
        (t, [
          ("FV CS01", lookupLadder (fvCs01, t)),
          ("CVA CS01", lookupLadder (cvaCs01, t)),
          ("XVA CS01", lookupLadder (totXvaCs01, t))
        ])) cdsTenors

      val panel4 =
        Plot.single (
          Plot.withTheme theme (
            Plot.withTitle "ACME-CORP Credit CS01 Ladder" (
              Plot.withSubtitle "Fair Value vs. CVA & Total XVA CS01 (USD / bp)" (
                Plot.withXLabel "CDS Pillar Tenor" (
                  Plot.withYLabel "CS01 (USD / bp)" (
                    Plot.withLegend Plot.LegendOutsideRight (
                      Plot.plot2d [
                        Plot.withColor cGray (Plot.withLineWidth 0.8 (Plot.hline 0.0)),
                        Plot.groupedBar cs01Groups
                      ])))))))

      (* ---- 9. Compose 2x2 Publication Figure & Export PNG / SVG 2 / PDF 2.0 ---- *)
      val figure = Plot.grid {rows = 2, cols = 2, gapPt = 14.0} [panel1, panel2, panel3, panel4]

      val cf = Plot.compile book figure
      val () = need (Vector.length (#panels2d cf) = 4 andalso Vector.length (#panels3d cf) = 0,
                     "expected 4 2D panels in compiled figure")

      val drawScene = #scene cf
      val rasterOpts : DrawRaster.options = {
        dpi = 72.0,
        tolerancePx = 0.20,
        hintText = FontRaster.HintNone,
        lcdText = false,
        clipRectPx = NONE,
        limits = DrawRaster.defaultLimits
      }
      val rasterImg = DrawRaster.rasterize rasterOpts drawScene
      val imgW = Image.width rasterImg
      val imgH = Image.height rasterImg
      val lumaVar = imageLumaVariance rasterImg
      val () = need (imgW > 650 andalso imgH > 400 andalso lumaVar > 50.0,
                     "rasterized PNG dimensions or pixel variance check failed")
      val pngBytes = Png.encode rasterImg
      val () = need (hasBytesPrefix (pngBytes, [0w137, 0w80, 0w78, 0w71, 0w13, 0w10, 0w26, 0w10]),
                     "invalid PNG magic signature")
      val pngHdr = Png.inspectHeader pngBytes
      val () = need (#width pngHdr = imgW andalso #height pngHdr = imgH, "PNG header mismatch")

      val svgDoc = SvgDraw.fromDraw (uniqueSvgTagIds drawScene)
      val svgDiags = SvgValidate.validate Svg.Svg2 svgDoc
      val () = need (SvgValidate.isValid Svg.Svg2 svgDoc andalso List.null svgDiags,
                     "SVG 2 validation failed")
      val svgText = Svg.toString svgDoc

      val pdfOpts : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Finance: Portfolio XVA, CSA Exposure & Incremental Risk",
        author = SOME "Rune Finance Example",
        embedOutlineFallback = false
      }
      val pdfBytes = PdfDraw.fromDrawBytes (book, pdfOpts) drawScene
      val () = need (hasAsciiPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")
      val pdfDoc = Pdf.parse pdfBytes
      val pdfDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 pdfDoc
      val () = need (Pdf.version pdfDoc = Pdf.Pdf2_0
                     andalso Pdf.pageCount pdfDoc = 1
                     andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 pdfDoc
                     andalso List.null pdfDiags,
                     "PDF 2.0 validation failed")

      val (pngSz, svgSz, pdfSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pPng = OS.Path.concat (dir, "portfolio_xva_and_risk.png")
            val pSvg = OS.Path.concat (dir, "portfolio_xva_and_risk.svg")
            val pPdf = OS.Path.concat (dir, "portfolio_xva_and_risk.pdf")
            val () = writeBytes (pPng, pngBytes)
            val () = writeText (pSvg, svgText)
            val () = writeBytes (pPdf, pdfBytes)
            val s1 = Position.toInt (OS.FileSys.fileSize pPng)
            val s2 = Position.toInt (OS.FileSys.fileSize pSvg)
            val s3 = Position.toInt (OS.FileSys.fileSize pPdf)
            val () = need (s1 = Word8Vector.length pngBytes
                           andalso s2 = String.size svgText
                           andalso s3 = Word8Vector.length pdfBytes,
                           "output file size mismatch")
          in (s1, s2, s3) end)
    in
      print "Finance Example 3: Portfolio XVA, CSA Collateral & Incremental Risk\n";
      print ("  portfolio: trades=" ^ Int.toString (Vector.length (#trades portfolio)) ^
             " nettingSets=" ^ Int.toString (Vector.length (#nettingSets xvaRep)) ^
             " baseFV=" ^ fmt2 (#baseFairValue tots) ^ " USD" ^
             " adjustedVal=" ^ fmt2 (#adjustedValue tots) ^ " USD\n");
      print ("  xva-totals: CVA=" ^ fmt2 (#cva tots) ^
             " DVA=" ^ fmt2 (#dva tots) ^
             " FCA=" ^ fmt2 (#fca tots) ^
             " FBA=" ^ fmt2 (#fba tots) ^
             " ColVA=" ^ fmt2 (#colva tots) ^
             " MVA=" ^ fmt2 (#mva tots) ^
             " totalXVA=" ^ fmt2 (#totalXva tots) ^ "\n");
      print ("  hedge-incremental: standaloneCVA=" ^ fmt2 (#cva (#standaloneXva incRes)) ^
             " marginalCVA=" ^ fmt2 (#cva (#marginalXva incRes)) ^
             " marginalTotalXVA=" ^ fmt2 (#totalXva (#marginalXva incRes)) ^ "\n");
      print ("  exposure-peaks: unnetted=" ^ fmt2 (#unnettedEpePeak xvaRep) ^
             " nettedUncoll=" ^ fmt2 (#nettedUncollateralizedEpePeak xvaRep) ^
             " csaMpor10=" ^ fmt2 (#collateralizedEpePeak xvaRep) ^
             " nettingBenefit=" ^ fmt2 (100.0 * #nettingBenefitRatio xvaRep) ^ "%\n");
      print ("  risk-cache: tradeHits=" ^ Int.toString (#tradeHits cStats) ^
             " tradeMisses=" ^ Int.toString (#tradeMisses cStats) ^
             " curveRebuildsSaved=" ^ Int.toString (#curveRebuildsSaved cStats) ^ "\n");
      print ("  artifacts: latinModern=" ^ Bool.toString hasLm ^
             " png=" ^ Int.toString imgW ^ "x" ^ Int.toString imgH ^ "(" ^ Int.toString pngSz ^ "B,var=" ^ fmt2 lumaVar ^ ")" ^
             " svg2=" ^ Int.toString svgSz ^ "B(diags=0)" ^
             " pdf2=" ^ Int.toString pdfSz ^ "B(diags=0)\n");
      case outOpt of
        NONE => ()
      | SOME dir =>
          print ("  saved: " ^ dir ^ " (portfolio_xva_and_risk.png, .svg, .pdf)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: portfolio_xva_and_risk [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = PortfolioXvaAndRiskExample.main ()
