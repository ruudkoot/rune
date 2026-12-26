(* Strongly typed canonical financial instruments across Cash, FX, Equity,
   Fixed Income, Interest Rate Derivatives, Credit Default Swaps, and bespoke
   `CustomContract` payoffs, with lossless lowering to `Contract.t`, directed
   `trade` perspective, and `portfolio` containers.

   Area: Mathematics, time, and finance

   Equivalents: QuantLib `Instrument` / `Swap` / `VanillaOption`; OpenGamma Strata `Trade` / `Product`. *)
signature INSTRUMENT =
sig
  (* Option payoff parity (call vs. put). *)
  datatype call_put =
      Call (* Right to buy at strike `max(S - K, 0)`. *)
    | Put  (* Right to sell at strike `max(K - S, 0)`. *)

  (* Interest-rate swap fixed-leg direction. *)
  datatype pay_receive =
      PayFixed     (* Pay fixed coupon, receive floating index. *)
    | ReceiveFixed (* Receive fixed coupon, pay floating index. *)

  (* Credit Default Swap protection direction. *)
  datatype protection_side =
      ProtectionBuyer  (* Pay running spread, receive `(1 - R) * notional` upon credit event. *)
    | ProtectionSeller (* Receive running spread, pay `(1 - R) * notional` upon credit event. *)

  (* Option exercise schedule style. *)
  datatype exercise_style =
      EuropeanExercise                      (* Exercise permitted only at `expiryDate`. *)
    | BermudanExercise of CivilDate.t vector (* Exercise permitted on the listed chronological dates. *)
    | AmericanExercise of {gridSteps : int} (* Continuous exercise discretized on `gridSteps` dates for PDE/MC. *)

  (* Single or double barrier monitoring type. *)
  datatype barrier_kind =
      UpAndOut             (* Knocks out if underlying reaches or exceeds `level`. *)
    | DownAndOut           (* Knocks out if underlying reaches or falls below `level`. *)
    | UpAndIn              (* Activates if underlying reaches or exceeds `level`. *)
    | DownAndIn            (* Activates if underlying reaches or falls below `level`. *)
    | DoubleKnockOut of real (* Knocks out if underlying exits `(level, upperLevel)`. *)

  (* Barrier monitoring specification (`observationDates = NONE` implies continuous / PDE monitoring). *)
  type barrier_spec = {
    kind : barrier_kind,
    level : real,
    rebate : real,
    observationDates : CivilDate.t vector option
  }

  (* Asian option averaging convention. *)
  datatype asian_kind =
      ArithmeticAverage (* Arithmetic mean of underlying fixings across observation dates. *)
    | GeometricAverage  (* Geometric mean of underlying fixings across observation dates. *)

  (* Multi-underlying equity basket aggregation function. *)
  datatype basket_payoff =
      WeightedSumBasket of real vector  (* Weighted sum `sum_i w_i * S_i(T)`. *)
    | BestOfBasket of real vector       (* Maximum normalized performance `max_i (S_i(T) / ref_i)`. *)
    | WorstOfBasket of real vector      (* Minimum normalized performance `min_i (S_i(T) / ref_i)`. *)
    | OutperformanceBasket of real * real (* Spread `w1 * S_1(T) - w2 * S_2(T)`. *)

  (* Bond coupon leg structure. *)
  datatype bond_coupon =
      ZeroCouponBond (* Single principal redemption at maturity with zero interim coupons. *)
    | FixedCouponBond of {
        couponRate : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count
      } (* Fixed-rate coupon bond over `schedule`. *)
    | FloatingRateBond of {
        indexCurveId : string,
        indexName : string,
        spreadBps : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count
      } (* Floating-rate note projecting off `indexCurveId` plus `spreadBps`. *)

  (* Interest-rate caplet / floorlet polarity. *)
  datatype cap_floor_kind =
      Cap   (* Sequence of caplets paying `max(L - K, 0)`. *)
    | Floor (* Sequence of floorlets paying `max(K - L, 0)`. *)

  (* Underlying fixed-vs-floating swap parameters for a European `Swaption`. *)
  type swaption_swap = {
    currency : Money.currency,
    notional : real,
    strikeRate : real,
    fixedSchedule : BusinessCalendar.schedule_spec,
    fixedDayCount : BusinessCalendar.day_count,
    floatSchedule : BusinessCalendar.schedule_spec,
    floatDayCount : BusinessCalendar.day_count,
    discountCurveId : string,
    projectionCurveId : string
  }

  (* Canonical financial instrument sum type across all initial asset classes plus arbitrary `CustomContract`. *)
  datatype t =
      Cash of {
        currency : Money.currency,
        amount : real,
        settlementDate : CivilDate.t
      } (* Spot or future-dated single-currency cashflow. *)
    | FxForward of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        notionalBase : real,
        strike : real,
        deliveryDate : CivilDate.t,
        settlementCcy : Money.currency option
      } (* Deliverable FX forward (`settlementCcy = NONE`) or cash-settled NDF (`SOME ccy`). *)
    | FxSwap of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        notionalBase : real,
        nearDate : CivilDate.t,
        nearRate : real,
        farDate : CivilDate.t,
        farRate : real
      } (* Simultaneous near-leg and opposite far-leg FX exchange. *)
    | FxOption of {
        baseCcy : Money.currency,
        quoteCcy : Money.currency,
        volSurfaceId : string,
        optionKind : call_put,
        exercise : exercise_style,
        barrier : barrier_spec option,
        notionalBase : real,
        strike : real,
        expiryDate : CivilDate.t,
        deliveryDate : CivilDate.t
      } (* Vanilla, American/Bermudan, or Barrier FX option on `baseCcy/quoteCcy`. *)
    | EquitySpot of {
        ticker : string,
        shares : real
      } (* Funded equity share position (`shares` positive = long, negative = short). *)
    | EquityOption of {
        ticker : string,
        optionKind : call_put,
        exercise : exercise_style,
        barrier : barrier_spec option,
        asian : (asian_kind * CivilDate.t vector) option,
        contracts : real,
        strike : real,
        expiryDate : CivilDate.t,
        settlementDate : CivilDate.t
      } (* Single-name equity European, American, Bermudan, Asian, or Barrier option. *)
    | EquityBasketOption of {
        tickers : string vector,
        payoff : basket_payoff,
        optionKind : call_put,
        exercise : exercise_style,
        currency : Money.currency,
        notional : real,
        strike : real,
        expiryDate : CivilDate.t,
        settlementDate : CivilDate.t
      } (* Multi-asset correlated equity basket / rainbow option. *)
    | Bond of {
        currency : Money.currency,
        notional : real,
        issueDate : CivilDate.t,
        maturityDate : CivilDate.t,
        discountCurveId : string,
        issuerEntityId : string option,
        coupon : bond_coupon
      } (* Risk-free (`issuerEntityId = NONE`) or risky defaultable zero, fixed, or floating bond. *)
    | InterestRateSwap of {
        currency : Money.currency,
        side : pay_receive,
        notional : real,
        notionalSchedule : (CivilDate.t * real) list option,
        fixedRate : real,
        fixedSchedule : BusinessCalendar.schedule_spec,
        fixedDayCount : BusinessCalendar.day_count,
        floatSchedule : BusinessCalendar.schedule_spec,
        floatDayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        projectionCurveId : string,
        fixingIndexId : string,
        floatSpreadBps : real
      } (* Multi-curve fixed-vs-floating IRS / OIS with optional amortizing notional schedule. *)
    | Swaption of {
        optionSide : pay_receive,
        expiryDate : CivilDate.t,
        volSurfaceId : string,
        volQuoteType : VolSurface.vol_quote_type,
        underlyingSwap : swaption_swap
      } (* European payer or receiver swaption calibrated against an IR volatility surface. *)
    | CapFloor of {
        currency : Money.currency,
        kind : cap_floor_kind,
        notional : real,
        strikeRate : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        projectionCurveId : string,
        volSurfaceId : string,
        volQuoteType : VolSurface.vol_quote_type,
        fixingIndexId : string
      } (* Strip of interest-rate caplets or floorlets. *)
    | CreditDefaultSwap of {
        referenceEntityId : string,
        currency : Money.currency,
        side : protection_side,
        notional : real,
        runningCouponBps : real,
        schedule : BusinessCalendar.schedule_spec,
        dayCount : BusinessCalendar.day_count,
        discountCurveId : string,
        upfrontAmount : real,
        upfrontDate : CivilDate.t option,
        accruedOnDefault : bool
      } (* ISDA standard single-name Credit Default Swap. *)
    | CustomContract of {
        label : string,
        productClass : Legal.product_class,
        reportingCcy : Money.currency,
        contract : Contract.t
      } (* Arbitrary bespoke derivative expressed directly in `Contract.t`. *)

  (* Directed financial trade binding an instrument to `ourParty` (reporting institution) and external `counterparty`. *)
  type trade = {
    id : string,
    instrument : t,
    ourParty : Legal.party_id,
    counterparty : Legal.party_id,
    tradeDate : CivilDate.t,
    masterAgreementId : string option,
    csaId : string option,
    book : string option
  }

  (* Named collection of trades valued under a shared reporting perspective and reporting currency. *)
  type portfolio = {
    id : string,
    ourParty : Legal.party_id,
    reportingCurrency : Money.currency,
    trades : trade vector
  }

  (* Maximum trades permitted in a single portfolio validation call (`100000`). *)
  val maxPortfolioTrades : int

  (* `productClass inst` returns the legal/regulatory `Legal.product_class` of `inst`.

     Example: `productClass (Cash {currency = Money.usd, amount = 100.0, settlementDate = CivilDate.fromYmd {year = 2026, month = 6, day = 1}}) = Legal.CashProduct` *)
  val productClass : t -> Legal.product_class

  (* `maturity inst` returns the final cashflow, delivery, or exercise maturity date of `inst`. *)
  val maturity : t -> CivilDate.t

  (* `currencies (m, inst)` returns all distinct ISO currencies involved in `inst`. *)
  val currencies : Market.t * t -> Money.currency list

  (* `dependencies (m, inst)` statically extracts all `Money.market_id` dependencies of `inst` for incremental repricing. *)
  val dependencies : Market.t * t -> Money.market_id_set

  (* `toContract env inst` canonically lowers any `Instrument.t` into an equivalent `Contract.t` payoff representation.

     Realized `#fixings env` are substituted for resets prior to `#asOf env`.

     Raises: `FinanceError.Error` if required historical fixings or schedules are invalid. *)
  val toContract : {
    asOf : CivilDate.t,
    market : Market.t,
    fixings : Market.fixings
  } -> t -> Contract.t

  (* `validatePortfolio pf` checks unique trade IDs, consistent `ourParty`, `maxPortfolioTrades`, and valid underlying contracts.

     Raises: `FinanceError.Error` if any portfolio invariant fails. *)
  val validatePortfolio : portfolio -> unit

  (* `toLegalRefs pf` extracts `Legal.trade_ref` descriptors for `Legal.resolveNettingSets`. *)
  val toLegalRefs : portfolio -> Legal.trade_ref list
end
