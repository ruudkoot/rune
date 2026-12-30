(* Standalone Rune-only example: Exotic Options Pricing Desk & Stochastic
   Volatility Smile Calibration (NAG S30):
     - Vectorized Heston stochastic-volatility grid pricing (OptionPricing.hestonGrid)
       and calibration (OptionPricing.hestonCalibrate) to a synthetic 5x3 market
       volatility surface
     - Vectorized Jaeckel (2015) implied volatility smile inversion
       (OptionPricing.impliedVolBlackGrid & impliedVolBlack) verifying machine-
       precision price/IV roundtrip (< 1e-12) and negative equity skew
     - Vanilla Black-Scholes put-call parity and analytical Greeks
     - Reiner-Rubinstein single-barrier options (Up/Down x In/Out) verifying
       exact Knock-In + Knock-Out = Vanilla parity and vectorized barrierGrid
     - Kemna-Vorst geometric Asian, Turnbull-Wakeman arithmetic Asian, and
       Curran (1994) conditioned bounds verifying Jensen ordering & parity
     - Conze-Viswanathan floating- and fixed-strike Lookback options
     - Bjerksund-Stensland (2002), Barone-Adesi-Whaley (1987), and Leisen-Reimer
       binomial tree American options verifying American >= European dominance
     - Optional --out DIR (or --out=DIR) writes report.md and results.json. *)
structure ExoticOptionsDeskExample =
struct
  structure OP = OptionPricing
  structure Ins = Instrument

  val spot = 100.0
  val rate = 0.04
  val divYield = 0.015

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("exotic_options_desk failed: " ^ msg)

  fun rv (xs : real list) : RealVector.vector = RealVector.fromList xs

  fun fmtReal (prec : int) (x : real) : string =
    let
      val v = if Real.abs x < 1.0e~15 then 0.0 else x
      val s = Real.fmt (StringCvt.FIX (SOME prec)) v
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun fmtSci (prec : int) (x : real) : string =
    let
      val s = Real.fmt (StringCvt.SCI (SOME prec)) x
    in
      String.translate (fn #"~" => "-" | c => str c) s
    end

  fun jsonReal (x : real) : Json.value =
    let
      val v = if Real.abs x < 1.0e~300 then 0.0 else x
      val s = Real.fmt (StringCvt.GEN (SOME 12)) v
    in
      Json.Number (String.translate (fn #"~" => "-" | c => str c) s)
    end

  fun jsonRealList (xs : real list) : Json.value =
    Json.Array (List.map jsonReal xs)

  (* ---- I/O & CLI helpers ---- *)

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir
               andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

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

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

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
              let val dir = String.extract (arg, 6, NONE) in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun runExample (outOpt : string option) : unit =
    let
      (* ================================================================== *)
      (* 1. Vectorized Heston Surface, Calibration & Jaeckel IV Smile       *)
      (* ================================================================== *)
      val trueHeston : OP.heston_params = {
        v0 = 0.04,
        kappa = 2.0,
        theta = 0.045,
        xi = 0.35,
        rho = ~0.65
      }
      val strikeList = [80.0, 90.0, 100.0, 110.0, 120.0]
      val expiryList = [0.25, 0.50, 1.00]
      val nK = List.length strikeList
      val nT = List.length expiryList
      val strikesT = Tensor.fromRealVector ([nK], rv strikeList)
      val expiriesT = Tensor.fromRealVector ([nT], rv expiryList)

      val mktPrices = OP.hestonGrid {
        limits = FinanceLimits.default,
        kind = Ins.Call,
        spot = spot,
        strikes = strikesT,
        expiries = expiriesT,
        rate = rate,
        divYield = divYield,
        params = trueHeston
      }

      (* Heston put-call parity check at ATM T=0.5 *)
      val hCallAtm = OP.heston {
        kind = Ins.Call, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, expiry = 0.50, params = trueHeston
      }
      val hPutAtm = OP.heston {
        kind = Ins.Put, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, expiry = 0.50, params = trueHeston
      }
      val hPcpErr = Real.abs (
        (#price hCallAtm - #price hPutAtm)
        - (spot * Math.exp (~divYield * 0.50) - 100.0 * Math.exp (~rate * 0.50)))
      val () = need (hPcpErr < 1.0e~8,
                     "Heston put-call parity violated: " ^ fmtSci 3 hPcpErr)

      val quotesList =
        List.concat (List.tabulate (nK, fn i =>
          List.tabulate (nT, fn j =>
            {
              kind = Ins.Call,
              strike = List.nth (strikeList, i),
              expiry = List.nth (expiryList, j),
              marketPrice = Tensor.get (mktPrices, [i, j]),
              weight = 1.0
            } : OP.heston_quote)))

      val calRes = OP.hestonCalibrate {
        spot = spot,
        rate = rate,
        divYield = divYield,
        quotes = Vector.fromList quotesList,
        initial = SOME {v0 = 0.055, kappa = 1.4, theta = 0.055, xi = 0.25, rho = ~0.40},
        maxIter = 50,
        tol = 1.0e~6
      }
      val calP = #params calRes
      val () = need (#rmse calRes < 1.0e~2 andalso #maxAbsError calRes < 3.0e~2,
                     "Heston calibration fit RMSE too high: " ^ fmtSci 3 (#rmse calRes))

      (* Vectorized Jaeckel (2015) implied volatility smile inversion *)
      val forwardsT = Tensor.fromRealVector ([nT],
        rv (List.map (fn t => spot * Math.exp ((rate - divYield) * t)) expiryList))
      val discT = Tensor.fromRealVector ([nT],
        rv (List.map (fn t => Math.exp (~rate * t)) expiryList))

      val ivGrid = OP.impliedVolBlackGrid {
        limits = FinanceLimits.default,
        kind = Ins.Call,
        forwards = forwardsT,
        strikes = strikesT,
        expiries = expiriesT,
        discountFactors = discT,
        targetPrices = mktPrices
      }

      (* Machine-precision roundtrip check: BS(IV) == marketPrice and impliedVolBlack(BS(IV)) == IV *)
      val (maxIvPriceErr, maxIvVolErr) =
        let
          fun lpI (i, pAcc, vAcc) =
            if i >= nK then (pAcc, vAcc)
            else
              let
                val k = List.nth (strikeList, i)
                fun lpJ (j, p2, v2) =
                  if j >= nT then (p2, v2)
                  else
                    let
                      val t = List.nth (expiryList, j)
                      val pMkt = Tensor.get (mktPrices, [i, j])
                      val volImp = Tensor.get (ivGrid, [i, j])
                      val bsBack = OP.blackScholes {
                        kind = Ins.Call, spot = spot, strike = k,
                        rate = rate, divYield = divYield, vol = volImp, expiry = t
                      }
                      val volBack = OP.impliedVolBlack {
                        kind = Ins.Call,
                        forward = spot * Math.exp ((rate - divYield) * t),
                        strike = k,
                        discountFactor = Math.exp (~rate * t),
                        expiry = t,
                        targetPrice = #price bsBack
                      }
                      val pe = Real.abs (#price bsBack - pMkt)
                      val ve = Real.abs (volBack - volImp)
                    in
                      lpJ (j + 1, Real.max (p2, pe), Real.max (v2, ve))
                    end
                val (p2, v2) = lpJ (0, pAcc, vAcc)
              in lpI (i + 1, p2, v2) end
        in lpI (0, 0.0, 0.0) end

      val iv6mSmile = List.tabulate (nK, fn i => Tensor.get (ivGrid, [i, 1]))
      val () = need (maxIvPriceErr < 1.0e~12 andalso maxIvVolErr < 1.0e~12,
                     "Jaeckel IV roundtrip exceeded 1e-12: priceErr="
                     ^ fmtSci 3 maxIvPriceErr ^ " volErr=" ^ fmtSci 3 maxIvVolErr)
      val () = need (List.nth (iv6mSmile, 0) > List.nth (iv6mSmile, 2)
                     andalso List.nth (iv6mSmile, 2) > List.nth (iv6mSmile, 4),
                     "Heston rho<0 smile must exhibit downward equity skew")

      (* ================================================================== *)
      (* 2. Vanilla Black-Scholes Put-Call Parity & Greeks                  *)
      (* ================================================================== *)
      val volDesk = 0.22
      val tDesk = 1.0
      val bsCall = OP.blackScholes {
        kind = Ins.Call, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val bsPut = OP.blackScholes {
        kind = Ins.Put, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val bsPcpErr = Real.abs (
        (#price bsCall - #price bsPut)
        - (spot * Math.exp (~divYield * tDesk) - 100.0 * Math.exp (~rate * tDesk)))
      val deltaParityErr = Real.abs ((#delta bsCall - #delta bsPut) - Math.exp (~divYield * tDesk))
      val () = need (bsPcpErr < 1.0e~12 andalso deltaParityErr < 1.0e~12,
                     "Black-Scholes put-call or delta parity violated")

      (* ================================================================== *)
      (* 3. Reiner-Rubinstein Barrier Options (In + Out = Vanilla Parity)   *)
      (* ================================================================== *)
      fun barrierParity (kind : Ins.call_put, inKind : OP.barrier_kind,
                         outKind : OP.barrier_kind, level : real) : real * real * real =
        let
          val bIn = OP.barrier {
            kind = kind, barrierKind = inKind, spot = spot, strike = 100.0,
            barrierLevel = level, rebate = 0.0, rate = rate, divYield = divYield,
            vol = volDesk, expiry = tDesk
          }
          val bOut = OP.barrier {
            kind = kind, barrierKind = outKind, spot = spot, strike = 100.0,
            barrierLevel = level, rebate = 0.0, rate = rate, divYield = divYield,
            vol = volDesk, expiry = tDesk
          }
          val van = OP.blackScholes {
            kind = kind, spot = spot, strike = 100.0,
            rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
          }
        in
          (#price bIn, #price bOut, Real.abs (#price bIn + #price bOut - #price van))
        end

      val (dicP, docP, downCallErr) = barrierParity (Ins.Call, OP.DownAndIn, OP.DownAndOut, 85.0)
      val (dipP, dopP, downPutErr) = barrierParity (Ins.Put, OP.DownAndIn, OP.DownAndOut, 85.0)
      val (uicP, uocP, upCallErr) = barrierParity (Ins.Call, OP.UpAndIn, OP.UpAndOut, 120.0)
      val (uipP, uopP, upPutErr) = barrierParity (Ins.Put, OP.UpAndIn, OP.UpAndOut, 120.0)
      val maxBarrierParityErr =
        Real.max (Real.max (downCallErr, downPutErr), Real.max (upCallErr, upPutErr))

      val docGrid = OP.barrierGrid {
        limits = FinanceLimits.default,
        kind = Ins.Call,
        barrierKind = OP.DownAndOut,
        spot = spot,
        strikes = Tensor.fromRealVector ([2], rv [95.0, 100.0]),
        expiries = Tensor.fromRealVector ([1], rv [tDesk]),
        barrierLevel = 85.0,
        rebate = 0.0,
        rate = rate,
        divYield = divYield,
        vol = volDesk
      }
      val docGridDiff = Real.abs (Tensor.get (docGrid, [1, 0]) - docP)
      val () = need (maxBarrierParityErr < 1.0e~10 andalso docGridDiff < 1.0e~12,
                     "Reiner-Rubinstein barrier in-out parity or grid check failed")

      (* ================================================================== *)
      (* 4. Asian Options: Geometric, Turnbull-Wakeman & Curran Bounds      *)
      (* ================================================================== *)
      val asianGeomCall = OP.asianGeometric {
        kind = Ins.Call, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val asianTwCall = OP.asianArithmetic {
        kind = Ins.Call, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val curranCall = OP.asianArithmeticCurran {
        kind = Ins.Call, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val curranPut = OP.asianArithmeticCurran {
        kind = Ins.Put, spot = spot, strike = 100.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val bCarry = rate - divYield
      val avgFwd = spot * (Math.exp (bCarry * tDesk) - 1.0) / (bCarry * tDesk)
      val asianPcpErr = Real.abs (
        (#price curranCall - #price curranPut)
        - Math.exp (~rate * tDesk) * (avgFwd - 100.0))

      val () = need (#price asianGeomCall <= #lowerBound curranCall + 1.0e~8
                     andalso #lowerBound curranCall <= #price curranCall + 1.0e~8
                     andalso #price curranCall <= #upperBound curranCall + 1.0e~8
                     andalso #upperBound curranCall <= #price bsCall,
                     "Asian option Jensen/Curran bound hierarchy violated")
      val () = need (asianPcpErr < 1.0e~6
                     andalso Real.abs (asianTwCall - #price curranCall) < 0.25,
                     "Asian Curran parity or Turnbull-Wakeman consistency failed")

      (* ================================================================== *)
      (* 5. Conze-Viswanathan Lookback Options                              *)
      (* ================================================================== *)
      val lbFloatCall = OP.lookback {
        kind = Ins.Call, lookbackKind = OP.FloatingStrike,
        spot = spot, strike = 100.0, extremum = 95.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val lbFixedCall = OP.lookback {
        kind = Ins.Call, lookbackKind = OP.FixedStrike,
        spot = spot, strike = 100.0, extremum = 102.0,
        rate = rate, divYield = divYield, vol = volDesk, expiry = tDesk
      }
      val lbGrid = OP.lookbackGrid {
        limits = FinanceLimits.default,
        kind = Ins.Call,
        lookbackKind = OP.FixedStrike,
        spot = spot,
        strikes = Tensor.fromRealVector ([2], rv [95.0, 100.0]),
        expiries = Tensor.fromRealVector ([1], rv [tDesk]),
        extremum = 102.0,
        rate = rate,
        divYield = divYield,
        vol = volDesk
      }
      val lbGridDiff = Real.abs (Tensor.get (lbGrid, [1, 0]) - #price lbFixedCall)
      val () = need (#price lbFloatCall > #price bsCall
                     andalso #price lbFixedCall > #price bsCall
                     andalso lbGridDiff < 1.0e~12,
                     "Lookback option dominance over vanilla or grid check failed")

      (* ================================================================== *)
      (* 6. American Options: Bjerksund-Stensland, BAW & Binomial Tree      *)
      (* ================================================================== *)
      val amK = 105.0
      val amVol = 0.25
      val euPut = OP.blackScholes {
        kind = Ins.Put, spot = spot, strike = amK,
        rate = 0.05, divYield = 0.01, vol = amVol, expiry = tDesk
      }
      val amPutBs = OP.americanBjerksundStensland {
        kind = Ins.Put, spot = spot, strike = amK,
        rate = 0.05, divYield = 0.01, vol = amVol, expiry = tDesk
      }
      val amPutBaw = OP.americanBaw {
        kind = Ins.Put, spot = spot, strike = amK,
        rate = 0.05, divYield = 0.01, vol = amVol, expiry = tDesk
      }
      val amPutTree = OP.americanTree {
        kind = Ins.Put, method = OP.LeisenReimer, steps = 301, richardson = true,
        spot = spot, strike = amK,
        rate = 0.05, divYield = 0.01, vol = amVol, expiry = tDesk
      }

      val euCallDiv = OP.blackScholes {
        kind = Ins.Call, spot = spot, strike = 95.0,
        rate = 0.03, divYield = 0.07, vol = amVol, expiry = tDesk
      }
      val amCallBs = OP.americanBjerksundStensland {
        kind = Ins.Call, spot = spot, strike = 95.0,
        rate = 0.03, divYield = 0.07, vol = amVol, expiry = tDesk
      }
      val amGrid = OP.americanGrid {
        limits = FinanceLimits.default,
        kind = Ins.Put,
        spot = spot,
        strikes = Tensor.fromRealVector ([2], rv [100.0, amK]),
        expiries = Tensor.fromRealVector ([1], rv [tDesk]),
        rate = 0.05,
        divYield = 0.01,
        vol = amVol
      }
      val amGridDiff = Real.abs (Tensor.get (amGrid, [1, 0]) - #price amPutBs)
      val amTreeDiff = Real.abs (#price amPutBs - #price amPutTree)
      val amBawDiff = Real.abs (#price amPutBs - #price amPutBaw)

      val () = need (#price amPutBs > #price euPut
                     andalso #price amPutBs >= amK - spot
                     andalso #price amCallBs > #price euCallDiv
                     andalso #price amCallBs >= spot - 95.0,
                     "American >= European or intrinsic dominance failed")
      val () = need (amTreeDiff < 0.08 andalso amBawDiff < 0.15 andalso amGridDiff < 1.0e~12,
                     "American BS2002 vs Tree/BAW/Grid discrepancy too large")

      (* ================================================================== *)
      (* 7. JSON & Markdown Report Export                                   *)
      (* ================================================================== *)
      val reportJson = Json.Object [
        ("example", Json.String "exotic_options_desk"),
        ("hestonCalibration", Json.Object [
          ("quotes", Json.int (List.length quotesList)),
          ("rmse", jsonReal (#rmse calRes)),
          ("maxAbsError", jsonReal (#maxAbsError calRes)),
          ("iterations", Json.int (#iterations calRes)),
          ("converged", Json.Bool (#converged calRes)),
          ("putCallParityErr", jsonReal hPcpErr),
          ("calibratedParams", Json.Object [
            ("v0", jsonReal (#v0 calP)),
            ("kappa", jsonReal (#kappa calP)),
            ("theta", jsonReal (#theta calP)),
            ("xi", jsonReal (#xi calP)),
            ("rho", jsonReal (#rho calP))
          ])
        ]),
        ("jaeckelImpliedVol", Json.Object [
          ("strikes", jsonRealList strikeList),
          ("smile6m", jsonRealList iv6mSmile),
          ("maxPriceRoundtripErr", jsonReal maxIvPriceErr),
          ("maxVolRoundtripErr", jsonReal maxIvVolErr)
        ]),
        ("vanilla", Json.Object [
          ("callPrice", jsonReal (#price bsCall)),
          ("putPrice", jsonReal (#price bsPut)),
          ("putCallParityErr", jsonReal bsPcpErr),
          ("deltaParityErr", jsonReal deltaParityErr)
        ]),
        ("barriers", Json.Object [
          ("downInCall", jsonReal dicP),
          ("downOutCall", jsonReal docP),
          ("downInPut", jsonReal dipP),
          ("downOutPut", jsonReal dopP),
          ("upInCall", jsonReal uicP),
          ("upOutCall", jsonReal uocP),
          ("upInPut", jsonReal uipP),
          ("upOutPut", jsonReal uopP),
          ("maxInOutParityErr", jsonReal maxBarrierParityErr),
          ("gridMatchErr", jsonReal docGridDiff)
        ]),
        ("asian", Json.Object [
          ("geometricCall", jsonReal (#price asianGeomCall)),
          ("turnbullWakemanCall", jsonReal asianTwCall),
          ("curranCall", jsonReal (#price curranCall)),
          ("curranLower", jsonReal (#lowerBound curranCall)),
          ("curranUpper", jsonReal (#upperBound curranCall)),
          ("curranPut", jsonReal (#price curranPut)),
          ("curranParityErr", jsonReal asianPcpErr)
        ]),
        ("lookback", Json.Object [
          ("floatingCall", jsonReal (#price lbFloatCall)),
          ("fixedCall", jsonReal (#price lbFixedCall)),
          ("gridMatchErr", jsonReal lbGridDiff)
        ]),
        ("american", Json.Object [
          ("europeanPut", jsonReal (#price euPut)),
          ("bjerksundStenslandPut", jsonReal (#price amPutBs)),
          ("baroneAdesiWhaleyPut", jsonReal (#price amPutBaw)),
          ("leisenReimerTreePut", jsonReal (#price amPutTree)),
          ("earlyExercisePremiumPut", jsonReal (#price amPutBs - #price euPut)),
          ("bsVsTreeDiff", jsonReal amTreeDiff),
          ("europeanDivCall", jsonReal (#price euCallDiv)),
          ("bjerksundStenslandDivCall", jsonReal (#price amCallBs))
        ])
      ]
      val jsonText = Json.encodeIndented 2 reportJson ^ "\n"
      val _ = Json.decode jsonText

      val mdText = String.concat [
        "# Exotic Options Pricing Desk & Heston Volatility Surface (`OptionPricing` / NAG `S30`)\n\n",
        "## 1. Vectorized Heston Calibration & Jaeckel Implied Volatility Smile\n",
        "- Calibrated across ", Int.toString (List.length quotesList), " strike-expiry quotes: ",
        "RMSE = ", fmtSci 3 (#rmse calRes), ", maxErr = ", fmtSci 3 (#maxAbsError calRes),
        " (", Int.toString (#iterations calRes), " iters)\n",
        "- Recovered params: v0=", fmtReal 4 (#v0 calP), ", kappa=", fmtReal 3 (#kappa calP),
        ", theta=", fmtReal 4 (#theta calP), ", xi=", fmtReal 3 (#xi calP),
        ", rho=", fmtReal 3 (#rho calP), "\n",
        "- 6M Jaeckel IV smile (K=80..120): [",
        String.concatWith ", " (List.map (fn v => fmtReal 2 (100.0 * v) ^ "%") iv6mSmile), "]\n",
        "- Jaeckel roundtrip errors: price=", fmtSci 2 maxIvPriceErr,
        ", vol=", fmtSci 2 maxIvVolErr, " (< 1e-12)\n\n",
        "## 2. Vanilla & Reiner-Rubinstein Barrier In-Out Parity\n",
        "- Black-Scholes ATM Call = ", fmtReal 5 (#price bsCall),
        ", Put = ", fmtReal 5 (#price bsPut), " (PCP err = ", fmtSci 2 bsPcpErr, ")\n",
        "- Down Call (H=85): In=", fmtReal 4 dicP, ", Out=", fmtReal 4 docP,
        "; Up Call (H=120): In=", fmtReal 4 uicP, ", Out=", fmtReal 4 uocP, "\n",
        "- Max Knock-In + Knock-Out - Vanilla parity error = ", fmtSci 2 maxBarrierParityErr, "\n\n",
        "## 3. Asian & Lookback Exotics\n",
        "- Asian Call (K=100, T=1): Geom=", fmtReal 4 (#price asianGeomCall),
        " <= CurranLB=", fmtReal 4 (#lowerBound curranCall),
        " <= Curran=", fmtReal 4 (#price curranCall),
        " <= CurranUB=", fmtReal 4 (#upperBound curranCall),
        " (TW=", fmtReal 4 asianTwCall, ", PCP err=", fmtSci 2 asianPcpErr, ")\n",
        "- Lookback Calls: Floating(min=95)=", fmtReal 4 (#price lbFloatCall),
        ", Fixed(max=102)=", fmtReal 4 (#price lbFixedCall), "\n\n",
        "## 4. American Early-Exercise Pricing (K=105 Put & High-Div Call)\n",
        "- Put: European=", fmtReal 4 (#price euPut),
        " < BS2002=", fmtReal 4 (#price amPutBs),
        " (BAW=", fmtReal 4 (#price amPutBaw),
        ", LR-301 Tree=", fmtReal 4 (#price amPutTree),
        ", |BS2002-Tree|=", fmtReal 4 amTreeDiff, ")\n",
        "- Dividend Call (q=7%): European=", fmtReal 4 (#price euCallDiv),
        " < BS2002=", fmtReal 4 (#price amCallBs), "\n"
      ]

      val (jsonSz, mdSz) =
        withOutputDir (outOpt, fn dir =>
          let
            val pJson = OS.Path.concat (dir, "results.json")
            val pMd = OS.Path.concat (dir, "report.md")
            val () = writeText (pJson, jsonText)
            val () = writeText (pMd, mdText)
            val s1 = Position.toInt (OS.FileSys.fileSize pJson)
            val s2 = Position.toInt (OS.FileSys.fileSize pMd)
            val () = need (s1 = String.size jsonText andalso s2 = String.size mdText,
                           "output artifact size mismatch")
          in
            (s1, s2)
          end)
    in
      print "=== Exotic Options Desk: Heston, Barriers, Asian, Lookback & American ===\n";
      print ("  Heston Calib:   RMSE=" ^ fmtSci 2 (#rmse calRes)
             ^ " v0=" ^ fmtReal 4 (#v0 calP) ^ " xi=" ^ fmtReal 3 (#xi calP)
             ^ " rho=" ^ fmtReal 3 (#rho calP) ^ " pcpErr=" ^ fmtSci 2 hPcpErr ^ "\n");
      print ("  Jaeckel IV:     6M skew " ^ fmtReal 2 (100.0 * List.nth (iv6mSmile, 0)) ^ "% -> "
             ^ fmtReal 2 (100.0 * List.nth (iv6mSmile, 4)) ^ "%"
             ^ " roundtripErr=" ^ fmtSci 2 (Real.max (maxIvPriceErr, maxIvVolErr)) ^ "\n");
      print ("  Barriers:       DOC=" ^ fmtReal 4 docP ^ " DIC=" ^ fmtReal 4 dicP
             ^ " maxInOutParityErr=" ^ fmtSci 2 maxBarrierParityErr ^ "\n");
      print ("  Asian/Lookback: Geom=" ^ fmtReal 4 (#price asianGeomCall)
             ^ " Curran=" ^ fmtReal 4 (#price curranCall)
             ^ " TW=" ^ fmtReal 4 asianTwCall
             ^ " LBFloat=" ^ fmtReal 4 (#price lbFloatCall) ^ "\n");
      print ("  American Put:   EU=" ^ fmtReal 4 (#price euPut)
             ^ " < BS2002=" ^ fmtReal 4 (#price amPutBs)
             ^ " (Tree=" ^ fmtReal 4 (#price amPutTree)
             ^ " diff=" ^ fmtReal 4 amTreeDiff ^ ")\n");
      print ("  Artifacts:      results.json=" ^ Int.toString jsonSz
             ^ "B report.md=" ^ Int.toString mdSz ^ "B\n");
      case outOpt of
        NONE => ()
      | SOME dir => print ("  Saved:          " ^ dir ^ " (results.json, report.md)\n")
    end

  fun main () : unit =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: exotic_options_desk [--out DIR]\n"
    | Run outOpt => runExample outOpt
end

val () = ExoticOptionsDeskExample.main ()
