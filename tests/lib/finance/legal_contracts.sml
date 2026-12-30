(* libraries: test/unit calendar finance *)
(* Unit tests for Legal (M5) and Contract (M6) of lib/finance
   (docs/plans/lib/finance.md). *)
structure FinanceLegalContractsTests =
struct
  val check = Expect.that

  fun raisesFinanceError f =
    (ignore (f ()); false) handle FinanceError.Error _ => true

  fun ymd (y, m, d) = CivilDate.fromYmd {year = y, month = m, day = d}

  fun approx (a : real, b : real, tol : real) =
    Real.abs (a - b) <= tol

  fun mkParty (id, name, curve, fPos, fNeg, rating) : Legal.party = {
    id = id,
    name = name,
    creditCurveId = curve,
    fundingSpreadPosBps = fPos,
    fundingSpreadNegBps = fNeg,
    rating = rating
  }

  fun mkMa {id, version, partyA, partyB, eff, term, enf, elig} : Legal.master_agreement = {
    id = id,
    version = version,
    partyA = partyA,
    partyB = partyB,
    effectiveDate = eff,
    terminationDate = term,
    closeOutNettingEnforceable = enf,
    eligibleProducts = elig
  }

  fun mkCsa {id, maId, eff, term, ccy, curve, dir, thC, thO, mtaC, mtaO, ia, mpor, elig} : Legal.csa = {
    id = id,
    masterAgreementId = maId,
    effectiveDate = eff,
    terminationDate = term,
    baseCurrency = ccy,
    collateralCurveId = curve,
    postingDirection = dir,
    thresholdCpty = thC,
    thresholdOwn = thO,
    mtaCpty = mtaC,
    mtaOwn = mtaO,
    independentAmount = ia,
    marginPeriodOfRiskDays = mpor,
    marginCalendar = BusinessCalendar.isoWeekends,
    eligibleProducts = elig
  }

  fun mkTrade {tid, our, cpty, pc, maId, csaId} : Legal.trade_ref = {
    tradeId = tid,
    ourParty = our,
    counterparty = cpty,
    productClass = pc,
    masterAgreementId = maId,
    csaId = csaId
  }

  (* ---- Legal Tests (M5) ---- *)

  fun legalBookValidation () =
    let
      val d1 = ymd (2024, 1, 1)
      val d2 = ymd (2026, 12, 31)
      val d0 = ymd (2023, 12, 31)
      val pUs = mkParty ("US", "Rune Bank", "US-CDS", 45.0, 35.0, SOME "AA")
      val pUsUpdated = mkParty ("US", "Rune Bank NA", "US-CDS-V2", 40.0, 30.0, SOME "AA+")
      val pC1 = mkParty ("CPTY1", "Alpha Corp", "CPTY1-CDS", 80.0, 60.0, SOME "A")
      val b0 = Legal.withParty (Legal.withParty (Legal.emptyBook, pUs), pC1)
      val bUpd = Legal.withParty (b0, pUsUpdated)
      val ma1 = mkMa {
        id = "ISDA-2002-A", version = Legal.Isda2002,
        partyA = "US", partyB = "CPTY1",
        eff = d1, term = SOME d2, enf = true, elig = NONE
      }
      val b1 = Legal.withMasterAgreement (b0, ma1)
      val csa1 = mkCsa {
        id = "CSA-VM-1", maId = "ISDA-2002-A",
        eff = d1, term = SOME d2, ccy = Money.usd, curve = "USD-SOFR",
        dir = Legal.TwoWay, thC = 0.0, thO = 0.0, mtaC = 250000.0, mtaO = 250000.0,
        ia = ~100000.0, mpor = 10, elig = NONE
      }
      val b2 = Legal.withCsa (b1, csa1)
      val nanVal = 0.0 / 0.0
    in
      check ("party registration and update",
        #id (Legal.party (b0, "US")) = "US"
        andalso #creditCurveId (Legal.party (bUpd, "US")) = "US-CDS-V2"
        andalso #rating (Legal.party (bUpd, "US")) = SOME "AA+");
      check ("MA and CSA lookups succeed",
        #id (Legal.masterAgreement (b2, "ISDA-2002-A")) = "ISDA-2002-A"
        andalso #id (Legal.csa (b2, "CSA-VM-1")) = "CSA-VM-1"
        andalso #marginPeriodOfRiskDays (Legal.csa (b2, "CSA-VM-1")) = 10);
      check ("unknown lookups raise FinanceError",
        raisesFinanceError (fn () => Legal.party (b2, "NOPE"))
        andalso raisesFinanceError (fn () => Legal.masterAgreement (b2, "NOPE"))
        andalso raisesFinanceError (fn () => Legal.csa (b2, "NOPE")));
      check ("withParty validation rejects empty/non-finite",
        raisesFinanceError (fn () => Legal.withParty (b0, mkParty ("", "Bad", "C", 0.0, 0.0, NONE)))
        andalso raisesFinanceError (fn () => Legal.withParty (b0, mkParty ("X", "Bad", "", 0.0, 0.0, NONE)))
        andalso raisesFinanceError (fn () => Legal.withParty (b0, mkParty ("X", "Bad", "C", Real.posInf, 0.0, NONE)))
        andalso raisesFinanceError (fn () => Legal.withParty (b0, mkParty ("X", "Bad", "C", 0.0, nanVal, NONE))));
      check ("withMasterAgreement validation",
        raisesFinanceError (fn () => Legal.withMasterAgreement (b0, mkMa {
          id = "", version = Legal.Isda1992, partyA = "US", partyB = "CPTY1",
          eff = d1, term = NONE, enf = true, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withMasterAgreement (b0, mkMa {
          id = "SELF", version = Legal.Isda2002, partyA = "US", partyB = "US",
          eff = d1, term = NONE, enf = true, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withMasterAgreement (b0, mkMa {
          id = "EMPTY-A", version = Legal.Isda2002, partyA = "", partyB = "CPTY1",
          eff = d1, term = NONE, enf = true, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withMasterAgreement (b0, mkMa {
          id = "INV-DATE", version = Legal.Isda2002, partyA = "US", partyB = "CPTY1",
          eff = d1, term = SOME d0, enf = true, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withMasterAgreement (b1, ma1)));
      check ("withCsa validation",
        raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "", maId = "ISDA-2002-A", eff = d1, term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = 10, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "BAD-MA", maId = "MISSING-MA", eff = d1, term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = 10, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "NEG-TH", maId = "ISDA-2002-A", eff = d1, term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = ~1.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = 10, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "NEG-MTA", maId = "ISDA-2002-A", eff = d1, term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = ~10.0, ia = 0.0, mpor = 10, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "NAN-IA", maId = "ISDA-2002-A", eff = d1, term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = nanVal, mpor = 10, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "NEG-MPOR", maId = "ISDA-2002-A", eff = d1, term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = ~1, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b1, mkCsa {
          id = "INV-CSA-DATE", maId = "ISDA-2002-A", eff = d1, term = SOME d0,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = 10, elig = NONE
        }))
        andalso raisesFinanceError (fn () => Legal.withCsa (b2, csa1)));
      check ("isMasterActiveOn and isCsaActiveOn inclusive bounds",
        not (Legal.isMasterActiveOn (ma1, d0))
        andalso Legal.isMasterActiveOn (ma1, d1)
        andalso Legal.isMasterActiveOn (ma1, ymd (2025, 6, 15))
        andalso Legal.isMasterActiveOn (ma1, d2)
        andalso not (Legal.isMasterActiveOn (ma1, ymd (2027, 1, 1)))
        andalso not (Legal.isCsaActiveOn (csa1, d0))
        andalso Legal.isCsaActiveOn (csa1, d1)
        andalso Legal.isCsaActiveOn (csa1, d2)
        andalso not (Legal.isCsaActiveOn (csa1, ymd (2027, 1, 1))))
    end

  fun legalNettingResolutionAndDeps () =
    let
      val pUs = mkParty ("US", "Rune Bank", "US-CDS", 45.0, 35.0, SOME "AA")
      val pA = mkParty ("BANK_A", "Alpha Bank", "BANKA-CDS", 60.0, 50.0, SOME "A+")
      val pB = mkParty ("CORP_B", "Beta Corp", "CORPB-CDS", 120.0, 90.0, SOME "BBB")
      val pC = mkParty ("UNNET_C", "Gamma LLC", "GAMMA-CDS", 200.0, 150.0, SOME "BB")

      (* MA-A: 2002 ISDA enforceable, all products, effective 2024-01-01 *)
      val maA = mkMa {
        id = "MA-A", version = Legal.Isda2002,
        partyA = "US", partyB = "BANK_A",
        eff = ymd (2024, 1, 1), term = NONE, enf = true, elig = NONE
      }
      (* MA-B: 1992 ISDA with reversed party order, Rates & Fx only, active 2024..2025-12-31 *)
      val maB = mkMa {
        id = "MA-B", version = Legal.Isda1992,
        partyA = "CORP_B", partyB = "US",
        eff = ymd (2024, 1, 1), term = SOME (ymd (2025, 12, 31)),
        enf = true, elig = SOME [Legal.RatesProduct, Legal.FxProduct]
      }
      (* MA-C: Unenforceable close-out netting jurisdiction -> must never net! *)
      val maC = mkMa {
        id = "MA-C", version = Legal.Isda1992,
        partyA = "US", partyB = "UNNET_C",
        eff = ymd (2024, 1, 1), term = NONE, enf = false, elig = NONE
      }

      (* Under MA-A:
         - CSA-A-OLD: active 2024..2025-12-31 (Rates)
         - CSA-A-NEW: active 2026..open (Rates)
         - CSA-A-EQ:  active 2024..open (Equity) *)
      val csaAOld = mkCsa {
        id = "CSA-A-OLD", maId = "MA-A",
        eff = ymd (2024, 1, 1), term = SOME (ymd (2025, 12, 31)),
        ccy = Money.usd, curve = "USD-FF", dir = Legal.OneWayCounterpartyPosts,
        thC = 5000000.0, thO = 0.0, mtaC = 500000.0, mtaO = 0.0,
        ia = 0.0, mpor = 15, elig = SOME [Legal.RatesProduct]
      }
      val csaANew = mkCsa {
        id = "CSA-A-NEW", maId = "MA-A",
        eff = ymd (2026, 1, 1), term = NONE,
        ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
        thC = 0.0, thO = 0.0, mtaC = 100000.0, mtaO = 100000.0,
        ia = 250000.0, mpor = 10, elig = SOME [Legal.RatesProduct]
      }
      val csaAEq = mkCsa {
        id = "CSA-A-EQ", maId = "MA-A",
        eff = ymd (2024, 1, 1), term = NONE,
        ccy = Money.eur, curve = "EUR-ESTR", dir = Legal.OneWayWePost,
        thC = 0.0, thO = 1000000.0, mtaC = 0.0, mtaO = 200000.0,
        ia = 0.0, mpor = 10, elig = SOME [Legal.EquityProduct]
      }

      val book =
        List.foldl (fn (p, b) => Legal.withParty (b, p)) Legal.emptyBook [pUs, pA, pB, pC]
      val book =
        List.foldl (fn (m, b) => Legal.withMasterAgreement (b, m)) book [maA, maB, maC]
      val book =
        List.foldl (fn (c, b) => Legal.withCsa (b, c)) book [csaAOld, csaANew, csaAEq]

      val trades = [
        mkTrade {tid = "T3-FX-A", our = "US", cpty = "BANK_A", pc = Legal.FxProduct, maId = NONE, csaId = NONE},
        mkTrade {tid = "T1-IRS-A", our = "US", cpty = "BANK_A", pc = Legal.RatesProduct, maId = NONE, csaId = NONE},
        mkTrade {tid = "T2-EQ-A", our = "US", cpty = "BANK_A", pc = Legal.EquityProduct, maId = SOME "MA-A", csaId = SOME "CSA-A-EQ"},
        mkTrade {tid = "T4-IRS-B", our = "US", cpty = "CORP_B", pc = Legal.RatesProduct, maId = NONE, csaId = NONE},
        mkTrade {tid = "T5-EQ-B", our = "US", cpty = "CORP_B", pc = Legal.EquityProduct, maId = NONE, csaId = NONE},
        mkTrade {tid = "T6-UNENF-C", our = "US", cpty = "UNNET_C", pc = Legal.RatesProduct, maId = NONE, csaId = NONE}
      ]

      val ns2025 = Legal.resolveNettingSets {
        asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book, trades = trades
      }
      val ns2026 = Legal.resolveNettingSets {
        asOf = ymd (2026, 6, 15), ourParty = "US", legalBook = book, trades = trades
      }

      fun findNs (nss : Legal.netting_set list, id : string) =
        List.find (fn ns => #nettingSetId ns = id) nss
    in
      (* In 2025: MA-A (3 trades in 3 pools: CSA-A-EQ, CSA-A-OLD, UNCOLLAT:MA-A),
         MA-B (T4-IRS-B only because T5-EQ-B is ineligible Equity),
         UNNETTED:T5-EQ-B, UNNETTED:T6-UNENF-C (unenforceable MA-C). *)
      check ("2025 netting set IDs sorted deterministically",
        List.map #nettingSetId ns2025
        = ["NS:MA-A", "NS:MA-B", "UNNETTED:T5-EQ-B", "UNNETTED:T6-UNENF-C"]);
      (case findNs (ns2025, "NS:MA-A") of
         NONE => Expect.fail "missing NS:MA-A in 2025"
       | SOME ns =>
           let
             val deps = Legal.dependenciesOfNettingSet (book, ns)
           in
             check ("2025 NS:MA-A pools and sorted trade IDs",
               #isNetted ns
               andalso #counterparty ns = "BANK_A"
               andalso #allTradeIds ns = ["T1-IRS-A", "T2-EQ-A", "T3-FX-A"]
               andalso List.map #poolId (#pools ns) = ["CSA:CSA-A-EQ", "CSA:CSA-A-OLD", "UNCOLLAT:MA-A"]);
             check ("2025 NS:MA-A dependencies include both credit curves and both CSA curves",
               Money.idMember (deps, Money.CreditCurveId "US-CDS")
               andalso Money.idMember (deps, Money.CreditCurveId "BANKA-CDS")
               andalso Money.idMember (deps, Money.YieldCurveId "USD-FF")
               andalso Money.idMember (deps, Money.YieldCurveId "EUR-ESTR")
               andalso not (Money.idMember (deps, Money.YieldCurveId "USD-SOFR")))
           end);

      (* In 2026: MA-A routes Rates to CSA-A-NEW (CSA-A-OLD terminated!),
         MA-B has expired -> T4-IRS-B becomes UNNETTED:T4-IRS-B! *)
      check ("2026 netting set IDs reflect MA-B expiration and CSA rollover",
        List.map #nettingSetId ns2026
        = ["NS:MA-A", "UNNETTED:T4-IRS-B", "UNNETTED:T5-EQ-B", "UNNETTED:T6-UNENF-C"]);
      (case findNs (ns2026, "NS:MA-A") of
         NONE => Expect.fail "missing NS:MA-A in 2026"
       | SOME ns =>
           let
             val deps = Legal.dependenciesOfNettingSet (book, ns)
           in
             check ("2026 NS:MA-A rolled over to CSA-A-NEW",
               List.map #poolId (#pools ns) = ["CSA:CSA-A-EQ", "CSA:CSA-A-NEW", "UNCOLLAT:MA-A"]);
             check ("2026 NS:MA-A dependencies include USD-SOFR and EUR-ESTR",
               Money.idMember (deps, Money.YieldCurveId "USD-SOFR")
               andalso Money.idMember (deps, Money.YieldCurveId "EUR-ESTR")
               andalso not (Money.idMember (deps, Money.YieldCurveId "USD-FF")))
           end);
      (case findNs (ns2026, "UNNETTED:T6-UNENF-C") of
         NONE => Expect.fail "missing UNNETTED:T6-UNENF-C"
       | SOME ns =>
           let
             val deps = Legal.dependenciesOfNettingSet (book, ns)
           in
             check ("unnetted singleton shape and credit dependency",
               not (#isNetted ns)
               andalso not (Option.isSome (#masterAgreement ns))
               andalso #allTradeIds ns = ["T6-UNENF-C"]
               andalso List.map #poolId (#pools ns) = ["UNCOLLAT:T6-UNENF-C"]
               andalso Money.idsToList deps = [Money.CreditCurveId "GAMMA-CDS"])
           end);

      (* Explicit expired CSA falls back to UNCOLLAT under active MA,
         empty trades list returns [], and canonical tie-breaking picks earliest ID. *)
      let
        val nsExpiredExplicitCsa = Legal.resolveNettingSets {
          asOf = ymd (2026, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "T-EXP-CSA", our = "US", cpty = "BANK_A", pc = Legal.RatesProduct,
                     maId = SOME "MA-A", csaId = SOME "CSA-A-OLD"}
          ]
        }
        val nsEmpty = Legal.resolveNettingSets {
          asOf = ymd (2026, 6, 15), ourParty = "US", legalBook = book, trades = []
        }
        val maA2 = mkMa {
          id = "MA-A2", version = Legal.Isda2002,
          partyA = "US", partyB = "BANK_A",
          eff = ymd (2024, 1, 1), term = NONE, enf = true, elig = NONE
        }
        val csaA0 = mkCsa {
          id = "CSA-A-000", maId = "MA-A",
          eff = ymd (2024, 1, 1), term = NONE,
          ccy = Money.usd, curve = "USD-SOFR", dir = Legal.TwoWay,
          thC = 0.0, thO = 0.0, mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = 5,
          elig = SOME [Legal.RatesProduct]
        }
        val bookTie = Legal.withCsa (Legal.withMasterAgreement (book, maA2), csaA0)
        val nsTie = Legal.resolveNettingSets {
          asOf = ymd (2026, 6, 15), ourParty = "US", legalBook = bookTie,
          trades = [
            mkTrade {tid = "T-TIE", our = "US", cpty = "BANK_A", pc = Legal.RatesProduct,
                     maId = NONE, csaId = NONE}
          ]
        }
      in
        check ("empty trades, expired explicit CSA fallback, and canonical tie-breaking",
          List.null nsEmpty
          andalso (case nsExpiredExplicitCsa of
                     [ns] => #nettingSetId ns = "NS:MA-A"
                             andalso List.map #poolId (#pools ns) = ["UNCOLLAT:MA-A"]
                   | _ => false)
          andalso (case nsTie of
                     [ns] => #nettingSetId ns = "NS:MA-A"
                             andalso List.map #poolId (#pools ns) = ["CSA:CSA-A-000"]
                   | _ => false))
      end;

      (* Error cases: duplicate tradeId, CSA/MA mismatch, wrong counterparty MA, self-trade *)
      check ("resolveNettingSets error guards",
        raisesFinanceError (fn () => Legal.resolveNettingSets {
          asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "DUP", our = "US", cpty = "BANK_A", pc = Legal.RatesProduct, maId = NONE, csaId = NONE},
            mkTrade {tid = "DUP", our = "US", cpty = "BANK_A", pc = Legal.FxProduct, maId = NONE, csaId = NONE}
          ]
        })
        andalso raisesFinanceError (fn () => Legal.resolveNettingSets {
          asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "X1", our = "US", cpty = "CORP_B", pc = Legal.RatesProduct,
                     maId = SOME "MA-B", csaId = SOME "CSA-A-OLD"}
          ]
        })
        andalso raisesFinanceError (fn () => Legal.resolveNettingSets {
          asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "X2", our = "US", cpty = "CORP_B", pc = Legal.RatesProduct,
                     maId = SOME "MA-A", csaId = NONE}
          ]
        })
        andalso raisesFinanceError (fn () => Legal.resolveNettingSets {
          asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "X3", our = "US", cpty = "US", pc = Legal.RatesProduct,
                     maId = NONE, csaId = NONE}
          ]
        })
        andalso raisesFinanceError (fn () => Legal.resolveNettingSets {
          asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "X4", our = "BANK_A", cpty = "CORP_B", pc = Legal.RatesProduct,
                     maId = NONE, csaId = NONE}
          ]
        })
        andalso raisesFinanceError (fn () => Legal.resolveNettingSets {
          asOf = ymd (2025, 6, 15), ourParty = "US", legalBook = book,
          trades = [
            mkTrade {tid = "X5", our = "US", cpty = "GHOST", pc = Legal.RatesProduct,
                     maId = NONE, csaId = NONE}
          ]
        }))
    end

  (* ---- Contract Tests (M6) ---- *)

  fun contractValidationAndBombs () =
    let
      fun nestGive (0, c) = c
        | nestGive (n, c) = nestGive (n - 1, Contract.Give c)

      fun nestNegObs (0, ob) = ob
        | nestNegObs (n, ob) = nestNegObs (n - 1, Contract.NegObs ob)

      fun nestNotCond (0, p) = p
        | nestNotCond (n, p) = nestNotCond (n - 1, Contract.NotCond p)

      fun dagBomb (0, c) = c
        | dagBomb (n, c) =
            let val sub = dagBomb (n - 1, c)
            in Contract.And (sub, sub) end

      val baseDate = ymd (2026, 1, 1)
      val exactDates = Vector.tabulate (Contract.maxExerciseDates, fn i => CivilDate.addDays (baseDate, i))
      val tooManyDates = Vector.tabulate (Contract.maxExerciseDates + 1, fn i => CivilDate.addDays (baseDate, i))
      val validWin = DateRange.closed (baseDate, CivilDate.addDays (baseDate, Contract.maxExerciseDates + 10))
      val tightWin = DateRange.closed (baseDate, CivilDate.addDays (baseDate, 1))
      val unsortedDates = Vector.fromList [CivilDate.addDays (baseDate, 5), CivilDate.addDays (baseDate, 2)]
      val dupDates = Vector.fromList [baseDate, baseDate]
      val outOfWinDates = Vector.fromList [baseDate, CivilDate.addDays (baseDate, 5)]

      val c512 = nestGive (Contract.maxContractDepth - 1, Contract.Zero)
      val c513 = nestGive (Contract.maxContractDepth, Contract.Zero)
      val c10000 = nestGive (10000, Contract.Zero)
      val cObsDeep = Contract.Scale (nestNegObs (Contract.maxContractDepth, Contract.Const 1.0), Contract.One Money.usd)
      val cCondDeep = Contract.Until (nestNotCond (Contract.maxContractDepth, Contract.FalseCond), Contract.One Money.usd)
      val cDagBomb = dagBomb (25, Contract.One Money.usd)

      (* Balanced allOf of 600 cashflows must stay shallow and validate cleanly. *)
      val cfs600 =
        List.tabulate (600, fn i => Contract.cashflow (CivilDate.addDays (baseDate, i), Money.usd, 1.0))
      val cAll600 = Contract.allOf cfs600

      val nanVal = 0.0 / 0.0
    in
      check ("constants match specification",
        Contract.maxContractDepth = 512
        andalso Contract.maxContractNodes = 100000
        andalso Contract.maxExerciseDates = 2500);
      check ("exact depth 512 passes and depth 513 / 10000 fail fast",
        Contract.depth c512 = 512
        andalso Contract.nodeCount c512 = 512
        andalso (Contract.validate c512; true)
        andalso raisesFinanceError (fn () => Contract.validate c513)
        andalso raisesFinanceError (fn () => Contract.validate c10000)
        andalso raisesFinanceError (fn () => Contract.validate cObsDeep)
        andalso raisesFinanceError (fn () => Contract.validate cCondDeep));
      check ("DAG exponential node bomb fails fast",
        raisesFinanceError (fn () => Contract.validate cDagBomb));
      check ("balanced allOf 600 cashflows has small depth and validates",
        Contract.depth cAll600 <= 20
        andalso (Contract.validate cAll600; true));
      check ("Anytime exerciseDates bounds, ordering, and window checks",
        (Contract.validate (Contract.Anytime {
           window = validWin, exerciseDates = exactDates, inner = Contract.One Money.usd
         }); true)
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Anytime {
          window = validWin, exerciseDates = tooManyDates, inner = Contract.One Money.usd
        }))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Anytime {
          window = validWin, exerciseDates = unsortedDates, inner = Contract.One Money.usd
        }))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Anytime {
          window = validWin, exerciseDates = dupDates, inner = Contract.One Money.usd
        }))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Anytime {
          window = tightWin, exerciseDates = outOfWinDates, inner = Contract.One Money.usd
        })));
      check ("non-finite Const rejected by validate",
        raisesFinanceError (fn () => Contract.validate (Contract.Scale (Contract.Const nanVal, Contract.One Money.usd)))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Scale (Contract.Const Real.posInf, Contract.One Money.usd)))
        andalso raisesFinanceError (fn () => Contract.validate (Contract.Until (
          Contract.GtObs (Contract.EquitySpotObs "AAPL", Contract.Const Real.negInf),
          Contract.One Money.usd))))
    end

  fun contractStaticAnalysis () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1 = ymd (2026, 6, 15)
      val d2 = ymd (2026, 12, 15)
      val d3 = ymd (2027, 6, 15)
      val d4 = ymd (2027, 12, 15)

      val timeless = Contract.Scale (Contract.DaysSince d0, Contract.One Money.usd)
      val singleEqCall = Contract.europeanCall {
        expiry = d2, settlement = d2, currency = Money.usd,
        notional = 100.0,
        underlying = Contract.AddObs (Contract.EquitySpotObs "AAPL", Contract.EquitySpotObs "AAPL"),
        strike = 150.0
      }
      val multiFactor =
        Contract.Until (
          Contract.DefaultedBy {entityId = "ACME", byDate = d4},
          Contract.And (
            Contract.When (Contract.AtDate d2,
              Contract.Scale (
                Contract.MulObs (
                  Contract.FxRateObs (Money.eur, Money.usd),
                  Contract.RunningAvgObs {
                    underlying = Contract.EquitySpotObs "SX5E",
                    dates = Vector.fromList [d1, d2]
                  }),
                Contract.One Money.usd)),
            Contract.When (Contract.AtDate d3,
              Contract.Scale (
                Contract.ForwardRateObs {
                  curveId = "EUR-ESTR",
                  dayCount = BusinessCalendar.Act360,
                  startDate = d2,
                  endDate = d3
                },
                Contract.One Money.eur))))

      val depsTimeless = Contract.dependencies timeless
      val depsSingle = Contract.dependencies singleEqCall
      val depsMulti = Contract.dependencies multiFactor
      val evs = Contract.eventDates multiFactor
      val dfFixSurv =
        Contract.Scale (
          Contract.AddObs (
            Contract.DiscountFactorObs {curveId = "USD-SOFR", maturity = d3},
            Contract.MulObs (
              Contract.FixingObs {indexId = "SOFR-3M", date = d1},
              Contract.SurvivalObs "CORP_Z")),
          Contract.One Money.usd)
      val depsDfs = Contract.dependencies dfFixSurv
    in
      check ("horizon is NONE for timeless contracts (including DaysSince)",
        Contract.horizon Contract.Zero = NONE
        andalso Contract.horizon timeless = NONE);
      check ("horizon finds latest date across When, DefaultedBy, ForwardRateObs, RunningAvg, DF, Fixing",
        Contract.horizon singleEqCall = SOME d2
        andalso Contract.horizon multiFactor = SOME d4
        andalso Contract.horizon dfFixSurv = SOME d3);
      check ("eventDates are strictly chronological and deduplicated",
        Vector.foldr op:: [] evs = [d1, d2, d3, d4]
        andalso Vector.foldr op:: [] (Contract.eventDates dfFixSurv) = [d1, d3]
        andalso Vector.length (Contract.eventDates timeless) = 0);
      check ("currencies sorted canonically and deduplicated",
        Contract.currencies multiFactor = [Money.eur, Money.usd]
        andalso Contract.currencies singleEqCall = [Money.usd]);
      check ("dependencies: 0 factors => empty; 1 factor => no CorrelationMatrixId",
        List.null (Money.idsToList depsTimeless)
        andalso Money.idsToList depsSingle = [Money.EquitySpotId "AAPL"]
        andalso not (Money.idMember (depsSingle, Money.CorrelationMatrixId)));
      check ("dependencies: >= 2 stochastic factors => includes CorrelationMatrixId",
        Money.idMember (depsMulti, Money.EquitySpotId "SX5E")
        andalso Money.idMember (depsMulti, Money.FxSpotId (Money.eur, Money.usd))
        andalso Money.idMember (depsMulti, Money.YieldCurveId "EUR-ESTR")
        andalso Money.idMember (depsMulti, Money.CreditCurveId "ACME")
        andalso Money.idMember (depsMulti, Money.CorrelationMatrixId)
        andalso Money.idMember (depsDfs, Money.YieldCurveId "USD-SOFR")
        andalso Money.idMember (depsDfs, Money.CreditCurveId "CORP_Z")
        andalso Money.idMember (depsDfs, Money.CorrelationMatrixId))
    end

  fun contractSimplification () =
    let
      val d1 = ymd (2026, 6, 1)
      val oneUsd = Contract.One Money.usd
      val eq = Contract.EquitySpotObs "MSFT"
      val c1 = Contract.simplify (Contract.Give (Contract.Give oneUsd))
      val c2 = Contract.simplify (Contract.Give Contract.Zero)
      val c3 = Contract.simplify (Contract.Scale (Contract.Const 0.0, oneUsd))
      val c4 = Contract.simplify (Contract.Scale (Contract.Const 1.0, oneUsd))
      val c5 = Contract.simplify (Contract.Scale (Contract.Const ~1.0, Contract.Give oneUsd))
      val c6 = Contract.simplify (Contract.And (Contract.Zero, Contract.And (oneUsd, Contract.Zero)))
      val c7 = Contract.simplify (Contract.Or (Contract.Zero, Contract.Zero))
      val c8 = Contract.simplify (Contract.Cond (Contract.NotCond Contract.FalseCond, oneUsd, Contract.Zero))
      val c9 = Contract.simplify (Contract.Cond (Contract.AndCond (Contract.TrueCond, Contract.FalseCond), oneUsd, Contract.Zero))
      val c10 = Contract.simplify (Contract.When (Contract.AtDate d1, Contract.Zero))
      val c11 = Contract.simplify (Contract.Until (Contract.LtObs (Contract.Const 1.0, Contract.Const 2.0), oneUsd))
      val c12 = Contract.simplify (Contract.Until (Contract.GtObs (Contract.Const 1.0, Contract.Const 2.0), oneUsd))
      val c13 = Contract.simplify (Contract.Scale (
        Contract.AddObs (Contract.MulObs (Contract.Const 0.0, eq),
                         Contract.DivObs (Contract.Const 10.0, Contract.Const 2.0)),
        Contract.Scale (Contract.Const 3.0, oneUsd)))
      val cDiv0 = Contract.simplify (Contract.Scale (Contract.DivObs (Contract.Const 1.0, Contract.Const 0.0), oneUsd))
      val cLogNeg = Contract.simplify (Contract.Scale (Contract.LogObs (Contract.Const ~2.0), oneUsd))
      val cSameFx = Contract.simplify (Contract.Scale (Contract.FxRateObs (Money.usd, Money.usd), oneUsd))
    in
      check ("Give (Give (One usd)) = One usd and Give Zero = Zero",
        (case c1 of Contract.One c => c = Money.usd | _ => false)
        andalso (case c2 of Contract.Zero => true | _ => false));
      check ("Scale 0 / 1 / -1 identities",
        (case c3 of Contract.Zero => true | _ => false)
        andalso (case c4 of Contract.One c => c = Money.usd | _ => false)
        andalso (case c5 of Contract.One c => c = Money.usd | _ => false));
      check ("And / Or / Cond / When / Until simplifications",
        (case c6 of Contract.One c => c = Money.usd | _ => false)
        andalso (case c7 of Contract.Zero => true | _ => false)
        andalso (case c8 of Contract.One c => c = Money.usd | _ => false)
        andalso (case c9 of Contract.Zero => true | _ => false)
        andalso (case c10 of Contract.Zero => true | _ => false)
        andalso (case c11 of Contract.Zero => true | _ => false)
        andalso (case c12 of Contract.One c => c = Money.usd | _ => false));
      check ("observable constant folding and Scale Const composition",
        (case c13 of
           Contract.Scale (Contract.Const k, Contract.One c) =>
             c = Money.usd andalso approx (k, 15.0, 1.0e~12)
         | _ => false)
        andalso (case cSameFx of Contract.One c => c = Money.usd | _ => false));
      check ("unsafe DivObs by 0 and LogObs of negative stay unfolded and finite",
        (case cDiv0 of
           Contract.Scale (Contract.DivObs (Contract.Const _, Contract.Const _), Contract.One _) => true
         | _ => false)
        andalso (case cLogNeg of
           Contract.Scale (Contract.LogObs (Contract.Const _), Contract.One _) => true
         | _ => false))
    end

  fun contractAdvanceSemantics () =
    let
      val d0 = ymd (2026, 1, 1)
      val d1 = ymd (2026, 4, 1)
      val d2 = ymd (2026, 7, 1)
      val d3 = ymd (2026, 10, 1)
      val d4 = ymd (2027, 1, 1)

      (* Deterministic path evaluator for tests. *)
      fun spotAt (d : CivilDate.t) : real =
        if d = d1 then 110.0
        else if d = d2 then 125.0
        else if d = d3 then 90.0
        else 140.0

      fun evalObs (d, ob) =
        case ob of
          Contract.Const x => x
        | Contract.EquitySpotObs "AAPL" => spotAt d
        | Contract.AddObs (a, b) => evalObs (d, a) + evalObs (d, b)
        | Contract.SubObs (a, b) => evalObs (d, a) - evalObs (d, b)
        | Contract.MulObs (a, b) => evalObs (d, a) * evalObs (d, b)
        | Contract.MaxObs (a, b) => Real.max (evalObs (d, a), evalObs (d, b))
        | Contract.MinObs (a, b) => Real.min (evalObs (d, a), evalObs (d, b))
        | Contract.NegObs a => ~(evalObs (d, a) : real)
        | _ => 0.0

      fun evalCond (d, p) =
        case p of
          Contract.TrueCond => true
        | Contract.FalseCond => false
        | Contract.NotCond q => not (evalCond (d, q))
        | Contract.AndCond (a, b) => evalCond (d, a) andalso evalCond (d, b)
        | Contract.OrCond (a, b) => evalCond (d, a) orelse evalCond (d, b)
        | Contract.DefaultedBy {entityId = "DEFAULTER", byDate} =>
            CivilDate.compare (d, d2) <> LESS andalso CivilDate.compare (d, byDate) <> GREATER
        | Contract.GtObs (a, b) => evalObs (d, a) > evalObs (d, b)
        | Contract.GeObs (a, b) => evalObs (d, a) >= evalObs (d, b)
        | Contract.LtObs (a, b) => evalObs (d, a) < evalObs (d, b)
        | Contract.LeObs (a, b) => evalObs (d, a) <= evalObs (d, b)
        | _ => false

      fun stepWith (fromD, toD, choose, c) =
        Contract.advance {
          fromDate = fromD,
          toDate = toD,
          evalObsAt = evalObs,
          evalCondAt = evalCond,
          chooseOr = choose
        } c

      (* 1. Multi-currency cashflows + Give across steps *)
      val cfs = Contract.allOf [
        Contract.cashflow (d1, Money.usd, 100.0),
        Contract.Give (Contract.cashflow (d1, Money.eur, 50.0)),
        Contract.cashflow (d2, Money.usd, 250.0)
      ]
      val (b1, r1) = stepWith (d0, d1, fn _ => true, cfs)
      val (b2, r2) = stepWith (d1, d2, fn _ => true, r1)

      (* 2. European Call with delayed settlement: expiry = d2 (S=125, K=100 -> 25*10=250),
         settlement = d3 (even though S drops to 90 at d3, payoff was fixed at expiry d2!). *)
      val callDelayed = Contract.europeanCall {
        expiry = d2, settlement = d3, currency = Money.usd,
        notional = 10.0, underlying = Contract.EquitySpotObs "AAPL", strike = 100.0
      }
      val (cb1, cr1) = stepWith (d0, d1, fn _ => true, callDelayed)
      val (cb2, cr2) = stepWith (d1, d2, fn _ => true, cr1)
      val (cb3, cr3) = stepWith (d2, d3, fn _ => true, cr2)
      (* Single step jumping across both expiry d2 and settlement d3 must ALSO fix at d2! *)
      val (cbJump, crJump) = stepWith (d0, d4, fn _ => true, callDelayed)

      (* 3. European Put OTM at d2 (S=125, K=100 -> 0) and ITM at d3 (S=90, K=100 -> 100) *)
      val putItm = Contract.europeanPut {
        expiry = d3, settlement = d3, currency = Money.usd,
        notional = 10.0, underlying = Contract.EquitySpotObs "AAPL", strike = 100.0
      }
      val (pb, pr) = stepWith (d2, d3, fn _ => true, putItm)

      (* 4. Until knock-out: coupon stream knocked out by barrier S > 120 at d2 *)
      val koCoupons =
        Contract.Until (
          Contract.GtObs (Contract.EquitySpotObs "AAPL", Contract.Const 120.0),
          Contract.allOf [
            Contract.cashflow (d1, Money.usd, 25.0),
            Contract.cashflow (d2, Money.usd, 25.0),
            Contract.cashflow (d3, Money.usd, 25.0)
          ])
      val (kb1, kr1) = stepWith (d0, d1, fn _ => true, koCoupons)
      val (kb2, kr2) = stepWith (d1, d2, fn _ => true, kr1)

      (* 5. Bermudan Anytime across [d1, d2, d3]:
         policy chooses to exercise ONLY when S >= 120 (holds at d1=110, exercises at d2=125). *)
      val berm = Contract.Anytime {
        window = DateRange.closed (d1, d3),
        exerciseDates = Vector.fromList [d1, d2, d3],
        inner = Contract.Scale (
          Contract.MaxObs (Contract.SubObs (Contract.EquitySpotObs "AAPL", Contract.Const 100.0), Contract.Const 0.0),
          Contract.One Money.usd)
      }
      fun bermPolicy (d, _, _) = spotAt d >= 120.0
      val (ab1, ar1) = stepWith (d0, d1, bermPolicy, berm)
      val (ab2, ar2) = stepWith (d1, d2, bermPolicy, ar1)
      (* Never-exercise policy expires to Zero at d3 *)
      val (nb1, nr1) = stepWith (d0, d3, fn _ => false, berm)
      (* Single multi-date step across (d0, d2] spanning [d1, d2] exercises at d2 *)
      val (abSpan, arSpan) = stepWith (d0, d2, bermPolicy, berm)

      (* 6. Or and Cond branching plus DefaultedBy knock-out *)
      val orContract = Contract.Or (Contract.cashflow (d1, Money.usd, 10.0), Contract.cashflow (d1, Money.usd, 40.0))
      val (obRight, orRight) = stepWith (d0, d1, fn _ => false, orContract)
      val condContract = Contract.When (Contract.AtDate d2,
        Contract.Cond (
          Contract.DefaultedBy {entityId = "DEFAULTER", byDate = d3},
          Contract.Scale (Contract.Const 60.0, Contract.One Money.usd),
          Contract.Scale (Contract.Const 5.0, Contract.One Money.usd)))
      val (condBag, condRes) = stepWith (d1, d2, fn _ => true, condContract)
    in
      check ("multi-step multi-currency cashflows and Give",
        approx (Money.amountIn (b1, Money.usd), 100.0, 1.0e~12)
        andalso approx (Money.amountIn (b1, Money.eur), ~50.0, 1.0e~12)
        andalso approx (Money.amountIn (b2, Money.usd), 250.0, 1.0e~12)
        andalso (case r2 of Contract.Zero => true | _ => false));
      check ("delayed-settlement European call fixes payoff at expiry d2 and settles at d3",
        List.null (Money.toAmounts cb1)
        andalso List.null (Money.toAmounts cb2)
        andalso approx (Money.amountIn (cb3, Money.usd), 250.0, 1.0e~12)
        andalso (case cr3 of Contract.Zero => true | _ => false)
        andalso approx (Money.amountIn (cbJump, Money.usd), 250.0, 1.0e~12)
        andalso (case crJump of Contract.Zero => true | _ => false));
      check ("same-day settlement European put ITM payoff",
        approx (Money.amountIn (pb, Money.usd), 100.0, 1.0e~12)
        andalso (case pr of Contract.Zero => true | _ => false));
      check ("Until knock-out pays d1 coupon and knocks out completely at d2",
        approx (Money.amountIn (kb1, Money.usd), 25.0, 1.0e~12)
        andalso (case kr1 of Contract.Until _ => true | _ => false)
        andalso List.null (Money.toAmounts kb2)
        andalso (case kr2 of Contract.Zero => true | _ => false));
      check ("Bermudan Anytime holds at d1, exercises at d2, multi-date span works, expires when unexercised",
        List.null (Money.toAmounts ab1)
        andalso (case ar1 of
                   Contract.Anytime {exerciseDates, ...} =>
                     Vector.foldr op:: [] exerciseDates = [d2, d3]
                 | _ => false)
        andalso approx (Money.amountIn (ab2, Money.usd), 25.0, 1.0e~12)
        andalso (case ar2 of Contract.Zero => true | _ => false)
        andalso approx (Money.amountIn (abSpan, Money.usd), 25.0, 1.0e~12)
        andalso (case arSpan of Contract.Zero => true | _ => false)
        andalso List.null (Money.toAmounts nb1)
        andalso (case nr1 of Contract.Zero => true | _ => false));
      check ("Or and Cond/DefaultedBy branching during advance",
        approx (Money.amountIn (obRight, Money.usd), 40.0, 1.0e~12)
        andalso (case orRight of Contract.Zero => true | _ => false)
        andalso approx (Money.amountIn (condBag, Money.usd), 60.0, 1.0e~12)
        andalso (case condRes of Contract.Zero => true | _ => false));
      check ("advance rejects inverted dates and non-finite evalObsAt",
        raisesFinanceError (fn () => stepWith (d2, d1, fn _ => true, Contract.Zero))
        andalso raisesFinanceError (fn () => Contract.advance {
          fromDate = d0,
          toDate = d1,
          evalObsAt = fn _ => Real.posInf,
          evalCondAt = evalCond,
          chooseOr = fn _ => true
        } (Contract.Scale (Contract.Const 1.0, Contract.One Money.usd))))
    end

  fun testAuditRegressions () =
    let
      (* 1. Legal.resolveNettingSets with masterAgreementId = NONE and explicit csaId on dual-MA counterparty *)
      val asOf = ymd (2026, 6, 15)
      val eff = ymd (2020, 1, 1)
      val b0 = Legal.withParty (Legal.emptyBook, mkParty ("OUR", "Our Bank", "OUR-CR", 10.0, 5.0, SOME "AA"))
      val b1 = Legal.withParty (b0, mkParty ("CP", "Counterparty", "CP-CR", 50.0, 20.0, SOME "A"))
      val b2 = Legal.withMasterAgreement (b1, mkMa {
        id = "MA-1", version = Legal.Isda2002, partyA = "OUR", partyB = "CP",
        eff = eff, term = NONE, enf = true, elig = NONE
      })
      val b3 = Legal.withMasterAgreement (b2, mkMa {
        id = "MA-2", version = Legal.Isda2002, partyA = "OUR", partyB = "CP",
        eff = eff, term = NONE, enf = true, elig = NONE
      })
      val b4 = Legal.withCsa (b3, mkCsa {
        id = "CSA-2", maId = "MA-2", eff = eff, term = NONE, ccy = Money.usd,
        curve = "USD-SOFR", dir = Legal.TwoWay, thC = 0.0, thO = 0.0,
        mtaC = 0.0, mtaO = 0.0, ia = 0.0, mpor = 10, elig = NONE
      })
      val resolved = Legal.resolveNettingSets {
        asOf = asOf,
        ourParty = "OUR",
        legalBook = b4,
        trades = [{
          tradeId = "T-CSA2",
          ourParty = "OUR",
          counterparty = "CP",
          productClass = Legal.RatesProduct,
          masterAgreementId = NONE,
          csaId = SOME "CSA-2"
        }]
      }
      val resolvedOk =
        case resolved of
          [ns] =>
            #isNetted ns
            andalso (case #masterAgreement ns of SOME ma => #id ma = "MA-2" | NONE => false)
            andalso (case #pools ns of [pl] => #poolId pl = "CSA:CSA-2" | _ => false)
        | _ => false

      (* 2. Contract.advance multi-date Until preserves pre-KO cashflows and knocks out later/nested events *)
      val d0 = ymd (2026, 1, 1)
      val d1 = ymd (2026, 3, 1)
      val d2 = ymd (2026, 6, 1)
      val d3 = ymd (2026, 9, 1)
      val d4 = ymd (2026, 12, 1)
      fun spotAt d =
        if d = d1 then 110.0
        else if d = d2 then 125.0
        else 90.0
      fun evalObs (d, ob) =
        case ob of
          Contract.Const x => x
        | Contract.EquitySpotObs _ => spotAt d
        | _ => 0.0
      fun evalCond (d, p) =
        case p of
          Contract.GtObs (a, b) => evalObs (d, a) > evalObs (d, b)
        | _ => false
      fun step (fromD, toD, c) =
        Contract.advance {
          fromDate = fromD, toDate = toD,
          evalObsAt = evalObs, evalCondAt = evalCond, chooseOr = fn _ => true
        } c
      val koCond = Contract.GtObs (Contract.EquitySpotObs "AAPL", Contract.Const 120.0)
      val koCoupons =
        Contract.Until (koCond, Contract.allOf [
          Contract.cashflow (d1, Money.usd, 25.0),
          Contract.cashflow (d2, Money.usd, 25.0),
          Contract.cashflow (d3, Money.usd, 25.0)
        ])
      val (bSpan, rSpan) = step (d0, d3, koCoupons)

      val nestedKo =
        Contract.When (Contract.AtDate d1,
          Contract.Until (koCond,
            Contract.When (Contract.AtDate d2, Contract.Scale (Contract.Const 50.0, Contract.One Money.usd))))
      val (bNested, rNested) = step (d0, d2, nestedKo)

      val koWithFuture =
        Contract.Until (koCond, Contract.allOf [
          Contract.cashflow (d1, Money.usd, 25.0),
          Contract.cashflow (d4, Money.usd, 25.0)
        ])
      val (bFut, rFut) = step (d0, d2, koWithFuture)
    in
      check ("Legal.resolveNettingSets derives parent MA from explicit csaId when maId=NONE on dual-MA counterparty",
        resolvedOk);
      check ("Contract.advance multi-date Until pays pre-KO d1 coupon and knocks out d2 and d3",
        approx (Money.amountIn (bSpan, Money.usd), 25.0, 1.0e~12)
        andalso (case rSpan of Contract.Zero => true | _ => false));
      check ("Contract.advance knocks out nested When(d1, Until(p, When(d2, ...))) when p triggers at d2",
        List.null (Money.toAmounts bNested)
        andalso (case rNested of Contract.Zero => true | _ => false));
      check ("Contract.advance multi-date Until kills future residual when KO triggers at toDate",
        approx (Money.amountIn (bFut, Money.usd), 25.0, 1.0e~12)
        andalso (case rFut of Contract.Zero => true | _ => false))
    end

  val tests =
    Test.describe "finance/legal_contracts"
      [Test.it "legal-book-validation-and-dates" legalBookValidation,
       Test.it "legal-netting-resolution-and-deps" legalNettingResolutionAndDeps,
       Test.it "contract-validation-and-bombs" contractValidationAndBombs,
       Test.it "contract-static-analysis" contractStaticAnalysis,
       Test.it "contract-simplification" contractSimplification,
       Test.it "contract-advance-semantics" contractAdvanceSemantics,
       Test.it "audit-regressions" testAuditRegressions]
end

structure FinanceLegalContractsTestsMain =
  Main (struct val name = "finance/legal_contracts" val tests = FinanceLegalContractsTests.tests end)
val () = FinanceLegalContractsTestsMain.main ()
