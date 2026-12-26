(* Point-in-time legal agreements: counterparty credit and funding profiles,
   ISDA 1992/2002 Master Agreements, VM/IM Credit Support Annexes (thresholds,
   MTAs, independent amounts, one-way/two-way posting, Margin Period of Risk),
   and deterministic as-of netting-set and collateral-pool resolution.

   Area: Mathematics, time, and finance

   Equivalents: OpenGamma Strata `LegalEntity` / `IsdaCreditCurve`; ORE `NettingSetManager`. *)
signature LEGAL =
sig
  (* Canonical counterparty or legal-entity identifier string. *)
  type party_id = string

  (* Product-class eligibility tag governing ISDA Master Agreement and CSA scope. *)
  datatype product_class =
      CashProduct   (* Cash balances and money-market deposits. *)
    | FxProduct     (* FX forwards, FX swaps, NDFs, and FX options. *)
    | EquityProduct (* Equity spots, single-name options, and equity basket options. *)
    | RatesProduct  (* Bonds, interest rate swaps, swaptions, and caps/floors. *)
    | CreditProduct (* Single-name credit default swaps and credit-linked trades. *)
    | HybridProduct (* Multi-asset or bespoke custom `Contract.t` derivatives. *)

  (* Counterparty or reporting-institution legal entity carrying credit and funding terms. *)
  type party = {
    id : party_id,
    name : string,
    creditCurveId : string,
    fundingSpreadPosBps : real,
    fundingSpreadNegBps : real,
    rating : string option
  }

  (* Governing ISDA Master Agreement edition. *)
  datatype isda_version =
      Isda1992 (* 1992 ISDA Master Agreement. *)
    | Isda2002 (* 2002 ISDA Master Agreement. *)

  (* Point-in-time ISDA Master Agreement defining close-out netting across eligible trades. *)
  type master_agreement = {
    id : string,
    version : isda_version,
    partyA : party_id,
    partyB : party_id,
    effectiveDate : CivilDate.t,
    terminationDate : CivilDate.t option,
    closeOutNettingEnforceable : bool,
    eligibleProducts : product_class list option
  }

  (* Variation-margin collateral posting asymmetry under a Credit Support Annex. *)
  datatype posting_direction =
      TwoWay                  (* Bilateral CSA: both parties post variation margin against negative MtM. *)
    | OneWayCounterpartyPosts (* Unilateral CSA: only the external counterparty posts collateral to us. *)
    | OneWayWePost            (* Unilateral CSA: only we post collateral to the external counterparty. *)

  (* Point-in-time Credit Support Annex attached beneath an ISDA Master Agreement. *)
  type csa = {
    id : string,
    masterAgreementId : string,
    effectiveDate : CivilDate.t,
    terminationDate : CivilDate.t option,
    baseCurrency : Money.currency,
    collateralCurveId : string,
    postingDirection : posting_direction,
    thresholdCpty : real,
    thresholdOwn : real,
    mtaCpty : real,
    mtaOwn : real,
    independentAmount : real,
    marginPeriodOfRiskDays : int,
    marginCalendar : BusinessCalendar.t,
    eligibleProducts : product_class list option
  }

  (* Immutable repository of legal entities, ISDA Master Agreements, and CSAs. *)
  type book

  (* Lightweight trade legal-routing descriptor extracted from `Instrument.portfolio`. *)
  type trade_ref = {
    tradeId : string,
    ourParty : party_id,
    counterparty : party_id,
    productClass : product_class,
    masterAgreementId : string option,
    csaId : string option
  }

  (* Resolved collateral sub-pool beneath a close-out netting set (`csa = NONE` indicates uncollateralized trades). *)
  type collateral_pool = {
    poolId : string,
    csa : csa option,
    tradeIds : string list
  }

  (* Resolved close-out netting set at valuation date `asOf` (`isNetted = false` for singleton unnetted trades). *)
  type netting_set = {
    nettingSetId : string,
    counterparty : party_id,
    masterAgreement : master_agreement option,
    isNetted : bool,
    pools : collateral_pool list,
    allTradeIds : string list
  }

  (* The empty legal agreement `book`. *)
  val emptyBook : book

  (* `withParty (b, p)` registers or updates party `p` in `b`.

     Raises: `FinanceError.Error` if `#id p` is empty or funding spreads are non-finite.

     Example: `let val p = {id = "US", name = "Rune Bank", creditCurveId = "US-CDS", fundingSpreadPosBps = 45.0, fundingSpreadNegBps = 35.0, rating = SOME "AA"} val b = withParty (emptyBook, p) in #id (party (b, "US")) = "US" end` *)
  val withParty : book * party -> book

  (* `withMasterAgreement (b, ma)` registers ISDA Master Agreement `ma` in `b`.

     Raises: `FinanceError.Error` if `partyA = partyB`, dates are inverted, or ID is empty. *)
  val withMasterAgreement : book * master_agreement -> book

  (* `withCsa (b, annex)` registers Credit Support Annex `annex` in `b`.

     Raises: `FinanceError.Error` if thresholds/MTAs/MPoR are negative, dates are inverted, or parent MA is missing. *)
  val withCsa : book * csa -> book

  (* `party (b, pid)` looks up legal entity `pid` in `b`.

     Raises: `FinanceError.Error` if `pid` is not registered. *)
  val party : book * party_id -> party

  (* `masterAgreement (b, maId)` looks up ISDA Master Agreement `maId` in `b`.

     Raises: `FinanceError.Error` if `maId` is not registered. *)
  val masterAgreement : book * string -> master_agreement

  (* `csa (b, csaId)` looks up Credit Support Annex `csaId` in `b`.

     Raises: `FinanceError.Error` if `csaId` is not registered. *)
  val csa : book * string -> csa

  (* `isMasterActiveOn (ma, asOf)` returns `true` iff `ma` is effective and not terminated on `asOf`. *)
  val isMasterActiveOn : master_agreement * CivilDate.t -> bool

  (* `isCsaActiveOn (annex, asOf)` returns `true` iff `annex` is effective and not terminated on `asOf`. *)
  val isCsaActiveOn : csa * CivilDate.t -> bool

  (* `resolveNettingSets spec` partitions `#trades spec` deterministically into unnetted singletons and ISDA close-out netting sets as of `#asOf spec`.

     Trades without an active enforceable ISDA MA stay unnetted; netted trades are grouped with their active CSA collateral pools.

     Raises: `FinanceError.Error` on duplicate trade IDs, unknown counterparties, or mismatched explicit agreement references. *)
  val resolveNettingSets : {
    asOf : CivilDate.t,
    ourParty : party_id,
    legalBook : book,
    trades : trade_ref list
  } -> netting_set list

  (* `dependenciesOfNettingSet (b, ns)` returns all `Money.market_id` credit curves and collateral discount curves required to evaluate XVA on `ns`. *)
  val dependenciesOfNettingSet : book * netting_set -> Money.market_id_set
end
