(* Point-in-time legal agreements: counterparty credit and funding profiles,
   ISDA 1992/2002 Master Agreements, VM/IM Credit Support Annexes (thresholds,
   MTAs, independent amounts, one-way/two-way posting, Margin Period of Risk),
   and deterministic as-of netting-set and collateral-pool resolution
   (docs/plans/lib/finance.md, M5). *)

(* Implements: LEGAL *)
structure Legal :> LEGAL =
struct
  type party_id = string

  datatype product_class =
      CashProduct
    | FxProduct
    | EquityProduct
    | RatesProduct
    | CreditProduct
    | HybridProduct

  type party = {
    id : party_id,
    name : string,
    creditCurveId : string,
    fundingSpreadPosBps : real,
    fundingSpreadNegBps : real,
    rating : string option
  }

  datatype isda_version =
      Isda1992
    | Isda2002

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

  datatype posting_direction =
      TwoWay
    | OneWayCounterpartyPosts
    | OneWayWePost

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

  (* Balanced AVL map keyed by string for O(log n) lookup/insert and
     deterministic lexicographic iteration. *)
  datatype 'a smap =
      SEmpty
    | SNode of int * string * 'a * 'a smap * 'a smap

  fun smapHeight SEmpty = 0
    | smapHeight (SNode (h, _, _, _, _)) = h

  fun smapMk (k, v, l, r) =
    SNode (1 + Int.max (smapHeight l, smapHeight r), k, v, l, r)

  fun smapRotRight (SNode (_, k, v, SNode (_, lk, lv, ll, lr), r)) =
        smapMk (lk, lv, ll, smapMk (k, v, lr, r))
    | smapRotRight t = t

  fun smapRotLeft (SNode (_, k, v, l, SNode (_, rk, rv, rl, rr))) =
        smapMk (rk, rv, smapMk (k, v, l, rl), rr)
    | smapRotLeft t = t

  fun smapBalance (k, v, l, r) =
    let
      val hl = smapHeight l
      val hr = smapHeight r
    in
      if hl > hr + 1 then
        (case l of
           SNode (_, _, _, ll, lr) =>
             if smapHeight lr > smapHeight ll then
               smapRotRight (smapMk (k, v, smapRotLeft l, r))
             else
               smapRotRight (smapMk (k, v, l, r))
         | SEmpty => smapMk (k, v, l, r))
      else if hr > hl + 1 then
        (case r of
           SNode (_, _, _, rl, rr) =>
             if smapHeight rl > smapHeight rr then
               smapRotLeft (smapMk (k, v, l, smapRotRight r))
             else
               smapRotLeft (smapMk (k, v, l, r))
         | SEmpty => smapMk (k, v, l, r))
      else
        smapMk (k, v, l, r)
    end

  fun smapInsert (SEmpty, k, v) = SNode (1, k, v, SEmpty, SEmpty)
    | smapInsert (SNode (_, nk, nv, l, r), k, v) =
        (case String.compare (k, nk) of
           LESS => smapBalance (nk, nv, smapInsert (l, k, v), r)
         | GREATER => smapBalance (nk, nv, l, smapInsert (r, k, v))
         | EQUAL => smapMk (k, v, l, r))

  fun smapFind (SEmpty, _) = NONE
    | smapFind (SNode (_, nk, nv, l, r), k) =
        (case String.compare (k, nk) of
           LESS => smapFind (l, k)
         | GREATER => smapFind (r, k)
         | EQUAL => SOME nv)

  fun smapToList t =
    let
      fun go (SEmpty, acc) = acc
        | go (SNode (_, k, v, l, r), acc) =
            go (l, (k, v) :: go (r, acc))
    in
      go (t, [])
    end

  fun smapValues t =
    let
      fun go (SEmpty, acc) = acc
        | go (SNode (_, _, v, l, r), acc) =
            go (l, v :: go (r, acc))
    in
      go (t, [])
    end

  type book = {
    parties : party smap,
    masterAgreements : master_agreement smap,
    csas : csa smap
  }

  type trade_ref = {
    tradeId : string,
    ourParty : party_id,
    counterparty : party_id,
    productClass : product_class,
    masterAgreementId : string option,
    csaId : string option
  }

  type collateral_pool = {
    poolId : string,
    csa : csa option,
    tradeIds : string list
  }

  type netting_set = {
    nettingSetId : string,
    counterparty : party_id,
    masterAgreement : master_agreement option,
    isNetted : bool,
    pools : collateral_pool list,
    allTradeIds : string list
  }

  (* ---- Deterministic Sorting Helpers ---- *)

  fun sortStrings xs =
    let
      fun merge ([], ys) = ys
        | merge (xs', []) = xs'
        | merge (x :: xt, y :: yt) =
            (case String.compare (x, y) of
               GREATER => y :: merge (x :: xt, yt)
             | _ => x :: merge (xt, y :: yt))
      fun split [] = ([], [])
        | split [x] = ([x], [])
        | split (x :: y :: rest) =
            let val (l, r) = split rest
            in (x :: l, y :: r) end
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let val (l, r) = split ys
            in merge (msort l, msort r) end
    in
      msort xs
    end

  (* ---- Validation Helpers ---- *)

  fun checkNonEmpty (whereName, fieldName, s) =
    if String.size s > 0 then ()
    else raise Money.FinanceError (whereName ^ ": " ^ fieldName ^ " must be non-empty")

  fun checkFinite (whereName, fieldName, x) =
    if Real.isFinite x then ()
    else raise Money.FinanceError (whereName ^ ": " ^ fieldName ^ " must be finite")

  fun checkNonNegReal (whereName, fieldName, x) =
    if Real.isFinite x andalso x >= 0.0 then ()
    else raise Money.FinanceError (whereName ^ ": " ^ fieldName ^ " must be finite and non-negative")

  fun checkDateWindow (whereName, eff, termOpt) =
    case termOpt of
      NONE => ()
    | SOME td =>
        if CivilDate.compare (td, eff) = LESS then
          raise Money.FinanceError (whereName ^ ": terminationDate precedes effectiveDate")
        else ()

  fun isDateActive (eff, termOpt, asOf) =
    CivilDate.compare (eff, asOf) <> GREATER
    andalso (case termOpt of
               NONE => true
             | SOME td => CivilDate.compare (asOf, td) <> GREATER)

  (* ---- Legal Book Construction & Lookups ---- *)

  val emptyBook : book = {
    parties = SEmpty,
    masterAgreements = SEmpty,
    csas = SEmpty
  }

  fun withParty (b : book, p : party) : book =
    let
      val _ = checkNonEmpty ("Legal.withParty", "id", #id p)
      val _ = checkNonEmpty ("Legal.withParty", "creditCurveId", #creditCurveId p)
      val _ = checkFinite ("Legal.withParty", "fundingSpreadPosBps", #fundingSpreadPosBps p)
      val _ = checkFinite ("Legal.withParty", "fundingSpreadNegBps", #fundingSpreadNegBps p)
    in
      {
        parties = smapInsert (#parties b, #id p, p),
        masterAgreements = #masterAgreements b,
        csas = #csas b
      }
    end

  fun withMasterAgreement (b : book, ma : master_agreement) : book =
    let
      val _ = checkNonEmpty ("Legal.withMasterAgreement", "id", #id ma)
      val _ = checkNonEmpty ("Legal.withMasterAgreement", "partyA", #partyA ma)
      val _ = checkNonEmpty ("Legal.withMasterAgreement", "partyB", #partyB ma)
      val _ =
        if #partyA ma = #partyB ma then
          raise Money.FinanceError ("Legal.withMasterAgreement: partyA and partyB must differ (" ^ #partyA ma ^ ")")
        else ()
      val _ = checkDateWindow ("Legal.withMasterAgreement", #effectiveDate ma, #terminationDate ma)
      val _ =
        case smapFind (#masterAgreements b, #id ma) of
          SOME _ =>
            raise Money.FinanceError ("Legal.withMasterAgreement: duplicate master agreement id: " ^ #id ma)
        | NONE => ()
    in
      {
        parties = #parties b,
        masterAgreements = smapInsert (#masterAgreements b, #id ma, ma),
        csas = #csas b
      }
    end

  fun withCsa (b : book, annex : csa) : book =
    let
      val _ = checkNonEmpty ("Legal.withCsa", "id", #id annex)
      val _ = checkNonEmpty ("Legal.withCsa", "masterAgreementId", #masterAgreementId annex)
      val _ = checkNonEmpty ("Legal.withCsa", "collateralCurveId", #collateralCurveId annex)
      val _ =
        case smapFind (#masterAgreements b, #masterAgreementId annex) of
          NONE =>
            raise Money.FinanceError ("Legal.withCsa: parent master agreement not found: " ^ #masterAgreementId annex)
        | SOME _ => ()
      val _ =
        case smapFind (#csas b, #id annex) of
          SOME _ =>
            raise Money.FinanceError ("Legal.withCsa: duplicate CSA id: " ^ #id annex)
        | NONE => ()
      val _ = checkNonNegReal ("Legal.withCsa", "thresholdCpty", #thresholdCpty annex)
      val _ = checkNonNegReal ("Legal.withCsa", "thresholdOwn", #thresholdOwn annex)
      val _ = checkNonNegReal ("Legal.withCsa", "mtaCpty", #mtaCpty annex)
      val _ = checkNonNegReal ("Legal.withCsa", "mtaOwn", #mtaOwn annex)
      val _ = checkFinite ("Legal.withCsa", "independentAmount", #independentAmount annex)
      val _ =
        if #marginPeriodOfRiskDays annex < 0 then
          raise Money.FinanceError "Legal.withCsa: marginPeriodOfRiskDays must be non-negative"
        else ()
      val _ = checkDateWindow ("Legal.withCsa", #effectiveDate annex, #terminationDate annex)
    in
      {
        parties = #parties b,
        masterAgreements = #masterAgreements b,
        csas = smapInsert (#csas b, #id annex, annex)
      }
    end

  fun party (b : book, pid : party_id) : party =
    case smapFind (#parties b, pid) of
      SOME p => p
    | NONE => raise Money.FinanceError ("Legal.party: unknown party: " ^ pid)

  fun masterAgreement (b : book, maId : string) : master_agreement =
    case smapFind (#masterAgreements b, maId) of
      SOME ma => ma
    | NONE => raise Money.FinanceError ("Legal.masterAgreement: unknown master agreement: " ^ maId)

  fun csa (b : book, csaId : string) : csa =
    case smapFind (#csas b, csaId) of
      SOME annex => annex
    | NONE => raise Money.FinanceError ("Legal.csa: unknown CSA: " ^ csaId)

  fun isMasterActiveOn (ma : master_agreement, asOf : CivilDate.t) : bool =
    isDateActive (#effectiveDate ma, #terminationDate ma, asOf)

  fun isCsaActiveOn (annex : csa, asOf : CivilDate.t) : bool =
    isDateActive (#effectiveDate annex, #terminationDate annex, asOf)

  (* ---- Netting-Set and Collateral-Pool Resolution ---- *)

  fun connectsParties (ma : master_agreement, p1 : party_id, p2 : party_id) : bool =
    (#partyA ma = p1 andalso #partyB ma = p2)
    orelse (#partyA ma = p2 andalso #partyB ma = p1)

  fun productEligible (eligOpt : product_class list option, pc : product_class) : bool =
    case eligOpt of
      NONE => true
    | SOME pcs => List.exists (fn p => p = pc) pcs

  type pool_acc = {
    csa : csa option,
    tradeIds : string list
  }

  type netted_acc = {
    counterparty : party_id,
    ma : master_agreement,
    pools : pool_acc smap,
    allTradeIds : string list
  }

  fun appendToListMap (m : 'a list smap, k : string, v : 'a) : 'a list smap =
    case smapFind (m, k) of
      NONE => smapInsert (m, k, [v])
    | SOME vs => smapInsert (m, k, v :: vs)

  fun reverseListMap (m : 'a list smap) : 'a list smap =
    List.foldl
      (fn ((k, vs), acc) => smapInsert (acc, k, List.rev vs))
      SEmpty
      (smapToList m)

  fun resolveNettingSets {
    asOf : CivilDate.t,
    ourParty : party_id,
    legalBook : book,
    trades : trade_ref list
  } : netting_set list =
    let
      (* Verify reporting institution is registered. *)
      val _ = party (legalBook, ourParty)

      (* Pre-index active enforceable MAs by counterparty in ascending MA-id order. *)
      val activeMAsByCpty : master_agreement list smap =
        let
          val raw =
            List.foldl
              (fn (ma, acc) =>
                 if #closeOutNettingEnforceable ma andalso isMasterActiveOn (ma, asOf) then
                   if #partyA ma = ourParty then
                     appendToListMap (acc, #partyB ma, ma)
                   else if #partyB ma = ourParty then
                     appendToListMap (acc, #partyA ma, ma)
                   else
                     acc
                 else
                   acc)
              SEmpty
              (smapValues (#masterAgreements legalBook))
        in
          reverseListMap raw
        end

      (* Pre-index active CSAs by parent MA id in ascending CSA-id order. *)
      val activeCsasByMa : csa list smap =
        let
          val raw =
            List.foldl
              (fn (annex, acc) =>
                 if isCsaActiveOn (annex, asOf) then
                   appendToListMap (acc, #masterAgreementId annex, annex)
                 else
                   acc)
              SEmpty
              (smapValues (#csas legalBook))
        in
          reverseListMap raw
        end

      fun findCanonicalMa (cpty : party_id, pc : product_class) : master_agreement option =
        case smapFind (activeMAsByCpty, cpty) of
          NONE => NONE
        | SOME mas => List.find (fn ma => productEligible (#eligibleProducts ma, pc)) mas

      fun findCanonicalCsa (maId : string, pc : product_class) : csa option =
        case smapFind (activeCsasByMa, maId) of
          NONE => NONE
        | SOME csas' => List.find (fn annex => productEligible (#eligibleProducts annex, pc)) csas'

      fun addTradeToNetted (nettedMap : netted_acc smap, ma : master_agreement, cpty : party_id,
                            poolId : string, csaOpt : csa option, tid : string) : netted_acc smap =
        let
          val nsId = "NS:" ^ #id ma
        in
          case smapFind (nettedMap, nsId) of
            NONE =>
              let
                val pools0 = smapInsert (SEmpty, poolId, {csa = csaOpt, tradeIds = [tid]})
              in
                smapInsert (nettedMap, nsId, {
                  counterparty = cpty,
                  ma = ma,
                  pools = pools0,
                  allTradeIds = [tid]
                })
              end
          | SOME acc =>
              let
                val updatedPools =
                  case smapFind (#pools acc, poolId) of
                    NONE => smapInsert (#pools acc, poolId, {csa = csaOpt, tradeIds = [tid]})
                  | SOME pa => smapInsert (#pools acc, poolId, {csa = #csa pa, tradeIds = tid :: #tradeIds pa})
              in
                smapInsert (nettedMap, nsId, {
                  counterparty = #counterparty acc,
                  ma = #ma acc,
                  pools = updatedPools,
                  allTradeIds = tid :: #allTradeIds acc
                })
              end
        end

      fun stepTrade (tr : trade_ref, (seen : unit smap, nettedMap : netted_acc smap, unnettedMap : netting_set smap)) =
        let
          val tid = #tradeId tr
          val cpty = #counterparty tr
          val _ = checkNonEmpty ("Legal.resolveNettingSets", "tradeId", tid)
          val _ =
            case smapFind (seen, tid) of
              SOME () =>
                raise Money.FinanceError ("Legal.resolveNettingSets: duplicate tradeId: " ^ tid)
            | NONE => ()
          val _ =
            if #ourParty tr <> ourParty then
              raise Money.FinanceError ("Legal.resolveNettingSets: trade " ^ tid ^ " ourParty mismatch")
            else ()
          val _ =
            if cpty = ourParty then
              raise Money.FinanceError ("Legal.resolveNettingSets: trade " ^ tid ^ " counterparty equals ourParty")
            else ()
          val _ = party (legalBook, cpty)

          (* Validate explicit CSA reference up front if supplied. *)
          val explicitCsaOpt : csa option =
            case #csaId tr of
              NONE => NONE
            | SOME cid =>
                let
                  val annex = csa (legalBook, cid)
                  val parentMa = masterAgreement (legalBook, #masterAgreementId annex)
                  val _ =
                    if not (connectsParties (parentMa, ourParty, cpty)) then
                      raise Money.FinanceError ("Legal.resolveNettingSets: CSA " ^ cid
                                                ^ " does not belong to parties (" ^ ourParty ^ ", " ^ cpty ^ ")")
                    else ()
                  val _ =
                    case #masterAgreementId tr of
                      NONE => ()
                    | SOME mid =>
                        if #masterAgreementId annex <> mid then
                          raise Money.FinanceError ("Legal.resolveNettingSets: CSA " ^ cid
                                                    ^ " belongs to MA " ^ #masterAgreementId annex
                                                    ^ ", not " ^ mid)
                        else ()
                in
                  SOME annex
                end

          (* Resolve governing active enforceable eligible Master Agreement. *)
          val govMaOpt : master_agreement option =
            case #masterAgreementId tr of
              SOME mid =>
                let
                  val ma = masterAgreement (legalBook, mid)
                  val _ =
                    if not (connectsParties (ma, ourParty, cpty)) then
                      raise Money.FinanceError ("Legal.resolveNettingSets: MA " ^ mid
                                                ^ " does not connect (" ^ ourParty ^ ", " ^ cpty ^ ")")
                    else ()
                in
                  if isMasterActiveOn (ma, asOf)
                     andalso #closeOutNettingEnforceable ma
                     andalso productEligible (#eligibleProducts ma, #productClass tr)
                  then SOME ma
                  else NONE
                end
            | NONE =>
                findCanonicalMa (cpty, #productClass tr)

          val seen' = smapInsert (seen, tid, ())
        in
          case govMaOpt of
            NONE =>
              let
                val nsId = "UNNETTED:" ^ tid
                val ns : netting_set = {
                  nettingSetId = nsId,
                  counterparty = cpty,
                  masterAgreement = NONE,
                  isNetted = false,
                  pools = [{poolId = "UNCOLLAT:" ^ tid, csa = NONE, tradeIds = [tid]}],
                  allTradeIds = [tid]
                }
              in
                (seen', nettedMap, smapInsert (unnettedMap, nsId, ns))
              end
          | SOME ma =>
              let
                val (poolId, csaOpt) =
                  case explicitCsaOpt of
                    SOME annex =>
                      if #masterAgreementId annex <> #id ma then
                        raise Money.FinanceError ("Legal.resolveNettingSets: CSA " ^ #id annex
                                                  ^ " belongs to MA " ^ #masterAgreementId annex
                                                  ^ ", not resolved MA " ^ #id ma)
                      else if isCsaActiveOn (annex, asOf)
                              andalso productEligible (#eligibleProducts annex, #productClass tr)
                      then ("CSA:" ^ #id annex, SOME annex)
                      else ("UNCOLLAT:" ^ #id ma, NONE)
                  | NONE =>
                      (case findCanonicalCsa (#id ma, #productClass tr) of
                         SOME annex => ("CSA:" ^ #id annex, SOME annex)
                       | NONE => ("UNCOLLAT:" ^ #id ma, NONE))
                val nettedMap' = addTradeToNetted (nettedMap, ma, cpty, poolId, csaOpt, tid)
              in
                (seen', nettedMap', unnettedMap)
              end
        end

      val (_, nettedMap, unnettedMap) =
        List.foldl stepTrade (SEmpty, SEmpty, SEmpty) trades

      val allMap : netting_set smap =
        List.foldl
          (fn ((nsId, acc : netted_acc), m) =>
             let
               val poolsList : collateral_pool list =
                 List.map
                   (fn (pid, pa : pool_acc) => {
                      poolId = pid,
                      csa = #csa pa,
                      tradeIds = sortStrings (#tradeIds pa)
                    })
                   (smapToList (#pools acc))
               val ns : netting_set = {
                 nettingSetId = nsId,
                 counterparty = #counterparty acc,
                 masterAgreement = SOME (#ma acc),
                 isNetted = true,
                 pools = poolsList,
                 allTradeIds = sortStrings (#allTradeIds acc)
               }
             in
               smapInsert (m, nsId, ns)
             end)
          unnettedMap
          (smapToList nettedMap)
    in
      smapValues allMap
    end

  fun dependenciesOfNettingSet (b : book, ns : netting_set) : Money.market_id_set =
    let
      val cpty = party (b, #counterparty ns)
      val baseIds = [Money.CreditCurveId (#creditCurveId cpty)]
      val withMaParties =
        case #masterAgreement ns of
          NONE => baseIds
        | SOME ma =>
            let
              fun addPartyIfPresent (pid, acc) =
                case smapFind (#parties b, pid) of
                  SOME p => Money.CreditCurveId (#creditCurveId p) :: acc
                | NONE => acc
            in
              addPartyIfPresent (#partyB ma, addPartyIfPresent (#partyA ma, baseIds))
            end
      val allIds =
        List.foldl
          (fn (pool : collateral_pool, acc) =>
             case #csa pool of
               NONE => acc
             | SOME annex => Money.YieldCurveId (#collateralCurveId annex) :: acc)
          withMaParties
          (#pools ns)
    in
      Money.idsFromList allIds
    end
end
