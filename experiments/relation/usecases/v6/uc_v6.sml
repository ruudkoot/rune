(* Canonical UC1..UC8, UC10, UC12a, UC12b workloads implemented in V6
   (--experimental-relations) + RelRt + V6Parity. *)
structure UcV6 :
sig
  val report : unit -> UcContract.variant_report
  val run : unit -> ParityHarness.table list
end =
struct
  order type CivilDate.t =
    CivilDate.compare and (fn d => #hash RelRt.intDict (CivilDate.toRataDie d))
  order type UcData.credit_rating =
    #compare UcData.creditRatingOrdHash and #hash UcData.creditRatingOrdHash
  order type Rational.t =
    Rational.compare and (fn r => #hash OrdHash.rational r)
  order type Term.t =
    #compare UcData.termOrdHash and #hash UcData.termOrdHash

  fun dateCell (d : CivilDate.t) : ParityHarness.cell =
    ParityHarness.CDate (CivilDate.toRataDie d)

  fun containsSubstr (needle : string, haystack : string) : bool =
    let
      val nn = String.size needle
      val hn = String.size haystack
      fun matchAt i j =
        if j >= nn then true
        else if String.sub (haystack, i + j) = String.sub (needle, j) then
          matchAt i (j + 1)
        else false
      fun go i =
        if i + nn > hn then false
        else if matchAt i 0 then true
        else go (i + 1)
    in
      if nn = 0 then true else go 0
    end

  fun isMissingToken (tok : string) : bool =
    List.exists (fn m => m = tok) (#missingTokens Csv.defaultConfig)

  fun parseOptReal (tok : string) : real option =
    if isMissingToken tok then NONE
    else
      case Real.fromString tok of
        SOME x => if Real.isFinite x then SOME x else NONE
      | NONE => NONE

  fun parseIntOrFail (lbl : string, s : string) : int =
    case Int.fromString s of
      SOME n => n
    | NONE => raise Fail ("UcV6: invalid int for " ^ lbl ^ ": " ^ s)

  fun sqlColInt (v : SqliteValue.value) : int =
    case v of
      SqliteValue.Int n => Int64.toInt n
    | _ => raise Fail "UcV6: expected SQLite Int"

  fun sqlColReal (v : SqliteValue.value) : real =
    case v of
      SqliteValue.Real x => x
    | SqliteValue.Int n => Real.fromLargeInt (Int64.toLarge n)
    | _ => raise Fail "UcV6: expected SQLite Real"

  fun sqlColText (v : SqliteValue.value) : string =
    case v of
      SqliteValue.Text s => s
    | _ => raise Fail "UcV6: expected SQLite Text"

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division                       *)
  (* ================================================================ *)

  fun runUc1 () : (string * ParityHarness.table) list =
    let
      val depts : UcData.uc1_dept relation key (deptId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc1_dept relation key (deptId))) UcData.uc1Depts
      val emps : UcData.uc1_emp relation key (empId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc1_emp relation key (empId))) UcData.uc1Emps
      val assigns : UcData.uc1_assign relation key (empId, projId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc1_assign relation key (empId, projId))) UcData.uc1Assignments
      val engProjs : UcData.uc1_proj_key relation key (projId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc1_proj_key relation key (projId))) UcData.uc1EngProjects
      val teamA : UcData.uc1_skill relation key (empId, tag) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc1_skill relation key (empId, tag))) UcData.uc1SkillTeamA
      val teamB : UcData.uc1_skill relation key (empId, tag) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc1_skill relation key (empId, tag))) UcData.uc1SkillTeamB

      val raRel =
        project
          (extend (naturalJoin (select emps (active = true), depts)) {
            totalComp = salary + 0.01 * budget
          })
          {empId, empName, deptName, totalComp}

      val semiRel =
        project (semijoin emps assigns) {empId, empName}

      val antiRel =
        project (antijoin emps assigns) {empId, empName}

      val setOpsRel =
        (teamA union teamB) difference (teamA intersect teamB)

      val divIds =
        divide (project assigns {empId, projId}) by engProjs

      val divideRel =
        project (naturalJoin divIds emps) {empId, empName}

      fun mk (name, rel, f) =
        (name,
         UcContract.makeTable {
           variant = "V6",
           workload = name,
           rows = List.map f (RelRt.toRows rel)
         })
    in
      [
        mk (UcContract.uc01Ra, raRel, fn r =>
          [V6Parity.intCell (#empId r), V6Parity.stringCell (#empName r),
           V6Parity.stringCell (#deptName r), V6Parity.realCell (#totalComp r)]),
        mk (UcContract.uc01Semijoin, semiRel, fn r =>
          [V6Parity.intCell (#empId r), V6Parity.stringCell (#empName r)]),
        mk (UcContract.uc01Antijoin, antiRel, fn r =>
          [V6Parity.intCell (#empId r), V6Parity.stringCell (#empName r)]),
        mk (UcContract.uc01SetOps, setOpsRel, fn r =>
          [V6Parity.intCell (#empId r), V6Parity.stringCell (#tag r)]),
        mk (UcContract.uc01Divide, divideRel, fn r =>
          [V6Parity.intCell (#empId r), V6Parity.stringCell (#empName r)])
      ]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  fun runUc2 () : (string * ParityHarness.table) list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams

      val regions : UcData.tpch_region relation key (r_regionkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_region relation key (r_regionkey))) (#regions d)
      val nations : UcData.tpch_nation relation key (n_nationkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_nation relation key (n_nationkey))) (#nations d)
      val suppliers : UcData.tpch_supplier relation key (s_suppkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_supplier relation key (s_suppkey))) (#suppliers d)
      val customers : UcData.tpch_customer relation key (c_custkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_customer relation key (c_custkey))) (#customers d)
      val parts : UcData.tpch_part relation key (p_partkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_part relation key (p_partkey))) (#parts d)
      val partsupps : UcData.tpch_partsupp relation key (ps_partkey, ps_suppkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_partsupp relation key (ps_partkey, ps_suppkey))) (#partsupps d)
      val orders : UcData.tpch_order relation key (o_orderkey) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_order relation key (o_orderkey))) (#orders d)
      val lineitems : UcData.tpch_lineitem relation key (l_orderkey, l_linenumber) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.tpch_lineitem relation key (l_orderkey, l_linenumber))) (#lineitems d)

      (* Q1 *)
      val q1Max = #q1MaxShipDate p
      val q1Filt = select lineitems (CivilDate.compare (l_shipdate, q1Max) <> GREATER)
      val q1Ext = extend q1Filt {
        disc_price = l_extendedprice * (1.0 - l_discount),
        charge = l_extendedprice * (1.0 - l_discount) * (1.0 + l_tax)
      }
      val q1Grp = groupby q1Ext by (l_returnflag, l_linestatus) {
        sum_qty = sum l_quantity,
        sum_base_price = sum l_extendedprice,
        sum_disc_price = sum disc_price,
        sum_charge = sum charge,
        avg_qty = avg l_quantity,
        avg_price = avg l_extendedprice,
        avg_disc = avg l_discount,
        count_order = count
      }
      val q1Ord = RelRt.orderBy [
        fn (a, b) => String.compare (#l_returnflag a, #l_returnflag b),
        fn (a, b) => String.compare (#l_linestatus a, #l_linestatus b)
      ] q1Grp

      (* Q3 *)
      val q3Seg = #q3Segment p
      val q3Cut = #q3Date p
      val q3Cust = select customers (c_mktsegment = q3Seg)
      val q3Orders = select orders (CivilDate.compare (o_orderdate, q3Cut) = LESS)
      val q3Lines = select lineitems (CivilDate.compare (l_shipdate, q3Cut) = GREATER)
      val q3Co = equijoin q3Cust q3Orders on (c_custkey = o_custkey)
      val q3Col = equijoin q3Co q3Lines on (o_orderkey = l_orderkey)
      val q3Ext = extend q3Col {rev = l_extendedprice * (1.0 - l_discount)}
      val q3Grp = groupby q3Ext by (l_orderkey, o_orderdate, o_shippriority) {
        revenue = sum rev
      }
      val q3Ord = RelRt.take 10 (RelRt.orderBy [
        fn (a, b) => Real.compare (#revenue b, #revenue a),
        fn (a, b) => CivilDate.compare (#o_orderdate a, #o_orderdate b),
        fn (a, b) => Int.compare (#l_orderkey a, #l_orderkey b)
      ] q3Grp)

      (* Q5 *)
      val q5RegName = #q5Region p
      val q5Start = #q5StartDate p
      val q5End = #q5EndDate p
      val q5Reg = select regions (r_name = q5RegName)
      val q5OrdFilt = select orders (
        CivilDate.compare (o_orderdate, q5Start) <> LESS andalso
        CivilDate.compare (o_orderdate, q5End) = LESS
      )
      val q5Rn = equijoin q5Reg nations on (r_regionkey = n_regionkey)
      val q5Rnc = equijoin q5Rn customers on (n_nationkey = c_nationkey)
      val q5Rnco = equijoin q5Rnc q5OrdFilt on (c_custkey = o_custkey)
      val q5Rncol = equijoin q5Rnco lineitems on (o_orderkey = l_orderkey)
      val q5All = equijoin q5Rncol suppliers on (l_suppkey = s_suppkey, n_nationkey = s_nationkey)
      val q5Ext = extend q5All {rev = l_extendedprice * (1.0 - l_discount)}
      val q5Grp = groupby q5Ext by (n_name) {revenue = sum rev}
      val q5Ord = RelRt.orderBy [
        fn (a, b) => Real.compare (#revenue b, #revenue a),
        fn (a, b) => String.compare (#n_name a, #n_name b)
      ] q5Grp

      (* Q9 *)
      val q9Sub = #q9PartSubstr p
      val q9Part = select parts (containsSubstr (q9Sub, p_name))
      val q9Pp = equijoin q9Part partsupps on (p_partkey = ps_partkey)
      val q9Pps = equijoin q9Pp suppliers on (ps_suppkey = s_suppkey)
      val q9Ppsn = equijoin q9Pps nations on (s_nationkey = n_nationkey)
      val q9Ppsnl = equijoin q9Ppsn lineitems on (p_partkey = l_partkey, s_suppkey = l_suppkey)
      val q9All = equijoin q9Ppsnl orders on (l_orderkey = o_orderkey)
      val q9Ext = extend q9All {
        nation = n_name,
        o_year = #year (CivilDate.toYmd o_orderdate),
        amount = l_extendedprice * (1.0 - l_discount) - ps_supplycost * l_quantity
      }
      val q9Grp = groupby q9Ext by (nation, o_year) {sum_profit = sum amount}
      val q9Ord = RelRt.orderBy [
        fn (a, b) => String.compare (#nation a, #nation b),
        fn (a, b) => Int.compare (#o_year b, #o_year a)
      ] q9Grp

      (* Q21 *)
      val q21NatName = #q21Nation p
      val q21Nat = select nations (n_name = q21NatName)
      val q21Sup = equijoin suppliers q21Nat on (s_nationkey = n_nationkey)
      val q21OrdF = select orders (o_orderstatus = "F")
      val q21Late = select lineitems (CivilDate.compare (l_receiptdate, l_commitdate) = GREATER)
      val q21SupL1 = equijoin q21Sup q21Late on (s_suppkey = l_suppkey)
      val q21SupL1Ord = equijoin q21SupL1 q21OrdF on (l_orderkey = o_orderkey)
      val q21MultiSup = select (groupby lineitems by (l_orderkey) {nSups = countDistinct l_suppkey}) (nSups > 1)
      val q21MultiLate = select (groupby q21Late by (l_orderkey) {nLateSups = countDistinct l_suppkey}) (nLateSups > 1)
      val q21HasL2 = semijoin q21SupL1Ord q21MultiSup on (l_orderkey = l_orderkey)
      val q21NoL3 = antijoin q21HasL2 q21MultiLate on (l_orderkey = l_orderkey)
      val q21Grp = groupby q21NoL3 by (s_name) {numwait = count}
      val q21Ord = RelRt.take 100 (RelRt.orderBy [
        fn (a, b) => Int.compare (#numwait b, #numwait a),
        fn (a, b) => String.compare (#s_name a, #s_name b)
      ] q21Grp)

      fun mkOrd (name, orel, f) =
        (name,
         UcContract.makeTable {
           variant = "V6",
           workload = name,
           rows = List.map f (RelRt.orderedToList orel)
         })
    in
      [
        mkOrd (UcContract.uc02Q1, q1Ord, fn r =>
          [V6Parity.stringCell (#l_returnflag r), V6Parity.stringCell (#l_linestatus r),
           V6Parity.realCell (#sum_qty r), V6Parity.realCell (#sum_base_price r),
           V6Parity.realCell (#sum_disc_price r), V6Parity.realCell (#sum_charge r),
           V6Parity.realCell (#avg_qty r), V6Parity.realCell (#avg_price r),
           V6Parity.realCell (#avg_disc r), V6Parity.intCell (#count_order r)]),
        mkOrd (UcContract.uc02Q3, q3Ord, fn r =>
          [V6Parity.intCell (#l_orderkey r), V6Parity.realCell (#revenue r),
           dateCell (#o_orderdate r), V6Parity.intCell (#o_shippriority r)]),
        mkOrd (UcContract.uc02Q5, q5Ord, fn r =>
          [V6Parity.stringCell (#n_name r), V6Parity.realCell (#revenue r)]),
        mkOrd (UcContract.uc02Q9, q9Ord, fn r =>
          [V6Parity.stringCell (#nation r), V6Parity.intCell (#o_year r),
           V6Parity.realCell (#sum_profit r)]),
        mkOrd (UcContract.uc02Q21, q21Ord, fn r =>
          [V6Parity.stringCell (#s_name r), V6Parity.intCell (#numwait r)])
      ]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  fun runUc3 () : (string * ParityHarness.table) list =
    let
      val r0 : UcData.oltp_account relation key (accountId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.oltp_account relation key (accountId)))
          UcData.uc3InitialAccounts

      fun applyOp (op1 : UcData.oltp_op, rel : UcData.oltp_account relation key (accountId)) =
        case op1 of
          UcData.OInsert row => RelRt.insert row rel
        | UcData.OUpsert row => RelRt.upsert row rel
        | UcData.ODelete aid => RelRt.delete (fn r => #accountId r = aid) rel

      val r1 = List.foldl applyOp r0 UcData.uc3Batch

      fun sumBalance (rel : UcData.oltp_account relation key (accountId)) : real =
        List.foldl (fn (r, s) => s + #balance r) 0.0 (RelRt.toRows rel)

      val rangeRows =
        RelRt.rangeLookup RelRt.intDict #accountId
          (SOME (#lo UcData.uc3RangeBounds)) (SOME (#hi UcData.uc3RangeBounds)) r1
      val nycRangeRel =
        select
          (RelRt.fromRows (RelRt.specOf (relation [] : UcData.oltp_account relation key (accountId))) rangeRows)
          (branch = UcData.uc3SecondaryBranch)
      val nycRangeOrd =
        RelRt.orderBy [fn (a, b) => Int.compare (#accountId a, #accountId b)] nycRangeRel

      val probeCount =
        List.foldl (fn (k, acc) =>
          if List.null (RelRt.lookup RelRt.intDict #accountId k r0) then acc else acc + 1)
          0 UcData.uc3ProbeKeys

      val conflictRaised =
        (ignore (RelRt.insert UcData.uc3ConflictRow r0); false)
        handle RelRt.KeyConflict _ => true

      val idempOk =
        RelRt.size (RelRt.insert UcData.uc3IdempotentRow r0) = RelRt.size r0

      val snapRel =
        relation [
          {metric = "before_batch_count", intVal = RelRt.size r0, realVal = sumBalance r0},
          {metric = "after_batch_count",  intVal = RelRt.size r1, realVal = sumBalance r1},
          {metric = "probe_found_count",  intVal = probeCount,    realVal = 0.0},
          {metric = "conflict_caught",    intVal = if conflictRaised andalso idempOk then 1 else 0, realVal = 0.0}
        ] key (metric)
    in
      [
        (UcContract.uc03Oltp,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc03Oltp,
           rows = List.map (fn r =>
             [V6Parity.intCell (#accountId r), V6Parity.stringCell (#branch r),
              V6Parity.intCell (#tier r), V6Parity.realCell (#balance r),
              V6Parity.stringCell (#status r)]) (RelRt.orderedToList nycRangeOrd)
         }),
        (UcContract.uc03Snapshot,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc03Snapshot,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#metric r), V6Parity.intCell (#intVal r),
              V6Parity.realCell (#realVal r)]) (RelRt.toRows snapRel)
         })
      ]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  fun runUc4 () : (string * ParityHarness.table) list =
    let
      val parsed = Csv.parseString Csv.defaultConfig UcData.uc4DirtyCsv
      type raw_etl_row = {
        id : int,
        region : string,
        product : string,
        amountOpt : real option,
        note : string
      }

      fun toRawRow (cells : string list) : raw_etl_row =
        case cells of
          [idS, regS, prodS, amtS, noteS] =>
            let
              val noteClean = if isMissingToken noteS then "N/A" else noteS
            in
              {
                id = parseIntOrFail ("uc04.id", idS),
                region = regS,
                product = prodS,
                amountOpt = parseOptReal amtS,
                note = noteClean
              }
            end
        | _ => raise Fail "UcV6: unexpected UC4 CSV row arity"

      val rawRows = List.map toRawRow (#rows parsed)
      val rawFiniteAmounts = List.mapPartial #amountOpt rawRows

      (* Step 1: Drop rows where note = "Drop if null" *)
      val rawRel : raw_etl_row relation key (id) =
        RelRt.fromRows (RelRt.specOf (relation [] : raw_etl_row relation key (id))) rawRows
      val filteredRel = select rawRel (note <> "Drop if null")

      (* Step 2: Deduplicate on (region, product, amount, note) keeping lowest id *)
      val sortedById =
        RelRt.orderedToList (RelRt.orderBy [fn (a, b) => Int.compare (#id a, #id b)] filteredRel)

      fun sameOptReal (NONE, NONE) = true
        | sameOptReal (SOME x, SOME y) = #compare RelRt.realDict (x, y) = EQUAL
        | sameOptReal _ = false

      fun sameDedupKey (a : raw_etl_row, b : raw_etl_row) : bool =
        #region a = #region b andalso #product a = #product b
        andalso sameOptReal (#amountOpt a, #amountOpt b) andalso #note a = #note b

      fun dedupKeepFirst ([], acc) = List.rev acc
        | dedupKeepFirst (r :: rs, acc) =
            if List.exists (fn seen => sameDedupKey (seen, r)) acc then
              dedupKeepFirst (rs, acc)
            else
              dedupKeepFirst (rs, r :: acc)

      val dedupRows = dedupKeepFirst (sortedById, [])
      val dedupRel : raw_etl_row relation key (id) =
        RelRt.fromRows (RelRt.specOf (relation [] : raw_etl_row relation key (id))) dedupRows

      (* Step 3: Product group mean of finite non-missing amounts in deduplicated table *)
      val nonMissing =
        extend (select dedupRel (Option.isSome amountOpt)) {
          amt = valOf amountOpt
        }
      val prodMeans =
        groupby nonMissing by (product) {
          meanAmt = avg amt
        }
      val joinedMeans =
        leftJoin dedupRel prodMeans on (product = product)
      val etlRel =
        project
          (extend joinedMeans {
            amount =
              case amountOpt of
                SOME a => a
              | NONE => Option.getOpt (meanAmt, 0.0)
          })
          {id, region, product, amount, note}

      val cleanAmounts = List.map #amount (RelRt.toRows etlRel)

      fun mkSummary (name : string, xs : real list) =
        let
          val s = Stats.summarize (Vector.fromList xs)
        in
          {
            metric = name,
            count = #n s,
            mean = #mean s,
            std = #sd s,
            min = #min s,
            median = #median s,
            max = #max s
          }
        end

      val descRel =
        relation [
          mkSummary ("amount_raw", rawFiniteAmounts),
          mkSummary ("amount_clean", cleanAmounts)
        ] key (metric)

      (* Pivot & Melt *)
      val pivotInput : UcData.uc4_pivot_row relation key (region, product) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc4_pivot_row relation key (region, product)))
          UcData.uc4StaticPivotRows

      fun findSale (pName : string) (rs : UcData.uc4_pivot_row list) : real =
        case List.find (fn r => #product r = pName) rs of
          SOME r => #sales r
        | NONE => 0.0

      val pivotRel =
        groupby pivotInput by (region) {
          Laptop = findSale "Laptop" rows,
          Phone = findSale "Phone" rows,
          Tablet = findSale "Tablet" rows
        }

      val meltedList =
        List.concat (List.map (fn r => [
          {region = #region r, product = "Laptop", sales = #Laptop r},
          {region = #region r, product = "Phone",  sales = #Phone r},
          {region = #region r, product = "Tablet", sales = #Tablet r}
        ]) (RelRt.toRows pivotRel))

      val meltRel : UcData.uc4_pivot_row relation key (region, product) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc4_pivot_row relation key (region, product)))
          meltedList

      (* Explode *)
      type exploded_row = {itemId : int, tag : string}
      val explodedList =
        List.concat (List.map (fn r =>
          List.map (fn tg => {itemId = #itemId r, tag = tg}) (#tags r)) UcData.uc4NestedTagRows)
      val explodeRel : exploded_row relation key (itemId, tag) =
        RelRt.fromRows (RelRt.specOf (relation [] : exploded_row relation key (itemId, tag)))
          explodedList
    in
      [
        (UcContract.uc04Etl,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc04Etl,
           rows = List.map (fn r =>
             [V6Parity.intCell (#id r), V6Parity.stringCell (#region r),
              V6Parity.stringCell (#product r), V6Parity.realCell (#amount r),
              V6Parity.stringCell (#note r)]) (RelRt.toRows etlRel)
         }),
        (UcContract.uc04Describe,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc04Describe,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#metric r), V6Parity.intCell (#count r),
              V6Parity.realCell (#mean r), V6Parity.realCell (#std r),
              V6Parity.realCell (#min r), V6Parity.realCell (#median r),
              V6Parity.realCell (#max r)]) (RelRt.toRows descRel)
         }),
        (UcContract.uc04Pivot,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc04Pivot,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#region r), V6Parity.realCell (#Laptop r),
              V6Parity.realCell (#Phone r), V6Parity.realCell (#Tablet r)]) (RelRt.toRows pivotRel)
         }),
        (UcContract.uc04Melt,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc04Melt,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#region r), V6Parity.stringCell (#product r),
              V6Parity.realCell (#sales r)]) (RelRt.toRows meltRel)
         }),
        (UcContract.uc04Explode,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc04Explode,
           rows = List.map (fn r =>
             [V6Parity.intCell (#itemId r), V6Parity.stringCell (#tag r)]) (RelRt.toRows explodeRel)
         })
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series + PlotCalendar SVG         *)
  (* ================================================================ *)

  fun runUc5 () : (string * ParityHarness.table) list =
    let
      val quotes : UcData.uc5_quote relation key (quoteId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc5_quote relation key (quoteId))) UcData.uc5Quotes
      val trades : UcData.uc5_trade relation key (tradeId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc5_trade relation key (tradeId))) UcData.uc5Trades

      val quotesOrd = RelRt.orderBy [fn (a, b) => Int.compare (#tsMs a, #tsMs b)] quotes
      val tradesOrd = RelRt.orderBy [fn (a, b) => Int.compare (#tsMs a, #tsMs b)] trades

      type asof_row = {tradeId : int, symbol : string, tsMs : int, tradePx : real, bidPx : real option}
      val asofSpec =
        RelRt.specOf (relation [] : asof_row relation key (tradeId))

      val asofRaw =
        RelRt.asofJoin RelRt.stringDict Int.compare asofSpec
          #symbol #tsMs #symbol #tsMs
          (fn (tr, qOpt) =>
            let
              val bid =
                case qOpt of
                  NONE => NONE
                | SOME q =>
                    if #tsMs tr - #tsMs q <= UcData.uc5AsofToleranceMs then SOME (#bidPx q)
                    else NONE
            in
              {
                tradeId = #tradeId tr,
                symbol = #symbol tr,
                tsMs = #tsMs tr,
                tradePx = #tradePx tr,
                bidPx = bid
              }
            end)
          (tradesOrd, quotesOrd)

      val asofOrd =
        RelRt.orderBy [
          fn (a, b) => String.compare (#symbol a, #symbol b),
          fn (a, b) => Int.compare (#tradeId a, #tradeId b)
        ] (RelRt.orderedToRel asofRaw)

      (* OHLCV resampling *)
      val bars : UcData.uc5_tick_bar relation key (symbol, date, seq) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc5_tick_bar relation key (symbol, date, seq)))
          UcData.uc5IntradayBars

      fun firstPrice (rs : UcData.uc5_tick_bar list) : real =
        case rs of
          [] => 0.0
        | x :: xs =>
            #price (List.foldl (fn (r, best) => if #seq r < #seq best then r else best) x xs)

      fun lastPrice (rs : UcData.uc5_tick_bar list) : real =
        case rs of
          [] => 0.0
        | x :: xs =>
            #price (List.foldl (fn (r, best) => if #seq r > #seq best then r else best) x xs)

      val ohlcvRel =
        groupby bars by (symbol, date) {
          openPx = firstPrice rows,
          high = max price,
          low = min price,
          closePx = lastPrice rows,
          volume = sum volume
        }

      val ohlcvOrd =
        RelRt.orderBy [
          fn (a, b) => String.compare (#symbol a, #symbol b),
          fn (a, b) => CivilDate.compare (#date a, #date b)
        ] ohlcvRel

      (* Partitioned window analytics *)
      type win_row = {
        symbol : string,
        date : CivilDate.t,
        close : real,
        prevClose : real,
        ret : real,
        sma20 : real,
        vol20 : real,
        drawdown : real,
        rank : int
      }

      val ohlcvList = RelRt.orderedToList ohlcvOrd

      fun processSymbol (sym : string) =
        let
          val symRows = List.filter (fn r => #symbol r = sym) ohlcvList
          val symRel =
            RelRt.fromRows
              (RelRt.specOf (relation [] : {symbol : string, date : CivilDate.t, openPx : real, high : real, low : real, closePx : real, volume : real} relation key (symbol, date)))
              symRows
          val symOrd =
            RelRt.orderBy [fn (a, b) => CivilDate.compare (#date a, #date b)] symRel

          val prevs =
            RelRt.window (1, 0) (fn (bef, _, _) =>
              case bef of
                [p] => SOME (#closePx p)
              | _ => NONE) symOrd

          val rollStats =
            RelRt.rolling 20 (fn xs =>
              let
                val s = Stats.summarize (Vector.fromList (List.map #closePx xs))
              in
                (#mean s, #sd s)
              end) symOrd

          val closesAll = List.map #closePx symRows
          val datesAll = List.map #date symRows

          fun calcCumMax ([], _, acc) = List.rev acc
            | calcCumMax (r :: rs, mxOpt, acc) =
                let
                  val c = #closePx r
                  val mx = case mxOpt of NONE => c | SOME m => Real.max (m, c)
                in
                  calcCumMax (rs, SOME mx, mx :: acc)
                end

          val cumMaxs = calcCumMax (symRows, NONE, [])

          fun rankOf (c : real) : int =
            1 + List.foldl (fn (x, cnt) => if x > c then cnt + 1 else cnt) 0 closesAll

          fun assemble (idx, [], _, _, _, acc) = List.rev acc
            | assemble (idx, r :: rs, pOpt :: ps, (m20, v20) :: stRest, cm :: cms, acc) =
                let
                  val acc' =
                    if idx >= 19 then
                      let
                        val c = #closePx r
                        val pc = Option.getOpt (pOpt, c)
                        val row : win_row = {
                          symbol = #symbol r,
                          date = #date r,
                          close = c,
                          prevClose = pc,
                          ret = (c - pc) / pc,
                          sma20 = m20,
                          vol20 = v20,
                          drawdown = (c - cm) / cm,
                          rank = rankOf c
                        }
                      in
                        row :: acc
                      end
                    else acc
                in
                  assemble (idx + 1, rs, ps, stRest, cms, acc')
                end
            | assemble _ = raise Fail "UcV6: UC5 window vector length mismatch"

          val winRows = assemble (0, symRows, prevs, rollStats, cumMaxs, [])
          val sma20List = List.map #sma20 winRows
          val vol20List = List.map #vol20 winRows
        in
          (winRows, datesAll, closesAll, sma20List, vol20List)
        end

      val symResults = List.map processSymbol UcData.uc5Symbols
      val allWinRows = List.concat (List.map #1 symResults)

      val () =
        case symResults of
          (_, dts, cls, smas, vols) :: _ =>
            ignore (UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v6.svg" {
              dates = dts, closes = cls, sma20 = smas, vol20 = vols
            })
        | [] => ()
    in
      [
        (UcContract.uc05Asof,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc05Asof,
           rows = List.map (fn r =>
             [V6Parity.intCell (#tradeId r), V6Parity.stringCell (#symbol r),
              V6Parity.intCell (#tsMs r), V6Parity.realCell (#tradePx r),
              V6Parity.optCell V6Parity.realCell (#bidPx r)]) (RelRt.orderedToList asofOrd)
         }),
        (UcContract.uc05Ohlcv,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc05Ohlcv,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#symbol r), dateCell (#date r),
              V6Parity.realCell (#openPx r), V6Parity.realCell (#high r),
              V6Parity.realCell (#low r), V6Parity.realCell (#closePx r),
              V6Parity.realCell (#volume r)]) ohlcvList
         }),
        (UcContract.uc05Window,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc05Window,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#symbol r), dateCell (#date r),
              V6Parity.realCell (#close r), V6Parity.realCell (#prevClose r),
              V6Parity.realCell (#ret r), V6Parity.realCell (#sma20 r),
              V6Parity.realCell (#vol20 r), V6Parity.realCell (#drawdown r),
              V6Parity.intCell (#rank r)]) allWinRows
         })
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog Fixpoint          *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val edges : UcData.uc6_edge relation key (src, dst) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc6_edge relation key (src, dst)))
          UcData.uc6GraphEdges

      val eLT = select edges (src < dst)
      val eGT = select edges (src > dst)

      val e1 = rename eLT {src = x, dst = y}
      val e2 = rename eLT {src = y, dst = z}
      val e3 = rename eGT {src = z, dst = x}
      val tris = semijoin (equijoin e1 e2 on (y = y)) e3 on (x = x, z = z)

      val ab = rename eLT {src = a, dst = b}
      val bc = rename eLT {src = b, dst = c}
      val ac = rename eLT {src = a, dst = c}
      val tri3 = semijoin (equijoin ab bc on (b = b)) ac on (a = a, c = c)
      val ad = rename eLT {src = a, dst = d}
      val bd = rename eLT {src = b, dst = d}
      val cd = rename eLT {src = c, dst = d}
      val cliques4 =
        semijoin (semijoin (equijoin tri3 cd on (c = c)) ad on (a = a, d = d)) bd on (b = b, d = d)

      val noSelf = select edges (src <> dst)
      val dab = rename noSelf {src = a, dst = b}
      val dac = rename noSelf {src = a, dst = c}
      val dbd = rename noSelf {src = b, dst = d}
      val dcd = rename noSelf {src = c, dst = d}
      val dabc = select (equijoin dab dac on (a = a)) (b < c)
      val dabcd = select (equijoin dabc dbd on (b = b)) (a <> d andalso c <> d)
      val diamonds = semijoin dabcd dcd on (c = c, d = d)

      val bom : UcData.uc6_bom_edge relation key (parent, child) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc6_bom_edge relation key (parent, child)))
          UcData.uc6BomEdges
      val baseReach = project (rename bom {parent = src, child = dst}) {src, dst}

      fun fixpoint (tc : {src : int, dst : int} relation key (src, dst),
                    delta : {src : int, dst : int} relation key (src, dst)) =
        if RelRt.isEmpty delta then tc
        else
          let
            val dRen = rename delta {dst = mid}
            val bRen = rename baseReach {src = mid, dst = nxt}
            val cand = rename (project (equijoin dRen bRen on (mid = mid)) {src, nxt} key (src, nxt)) {nxt = dst}
            val fresh = cand difference tc
          in
            fixpoint (tc union fresh, fresh)
          end

      val reach = fixpoint (baseReach, baseReach)
    in
      [
        (UcContract.uc06Triangles,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc06Triangles,
           rows = List.map (fn r =>
             [V6Parity.intCell (#x r), V6Parity.intCell (#y r), V6Parity.intCell (#z r)])
             (RelRt.toRows tris)
         }),
        (UcContract.uc06Cliques4,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc06Cliques4,
           rows = List.map (fn r =>
             [V6Parity.intCell (#a r), V6Parity.intCell (#b r),
              V6Parity.intCell (#c r), V6Parity.intCell (#d r)])
             (RelRt.toRows cliques4)
         }),
        (UcContract.uc06Diamonds,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc06Diamonds,
           rows = List.map (fn r =>
             [V6Parity.intCell (#a r), V6Parity.intCell (#b r),
              V6Parity.intCell (#c r), V6Parity.intCell (#d r)])
             (RelRt.toRows diamonds)
         }),
        (UcContract.uc06Reach,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc06Reach,
           rows = List.map (fn r =>
             [V6Parity.intCell (#src r), V6Parity.intCell (#dst r)])
             (RelRt.toRows reach)
         })
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance (IVM)                *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      val custs : UcData.uc7_customer relation key (custId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc7_customer relation key (custId)))
          UcData.uc7Customers
      val ords : UcData.uc7_order relation key (orderId) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc7_order relation key (orderId)))
          UcData.uc7Orders

      val custActive = project (select custs (active = true)) {custId, segment}
      val ordSpec = RelRt.specOf (relation [] : UcData.uc7_order relation key (orderId))

      val view0 = equijoin (select ords (priority <= 2)) custActive on (custId = custId)

      fun viewStats v =
        let
          val rows = RelRt.toRows v
          val sumAmt = List.foldl (fn (r, s) => s + #amount r) 0.0 rows
        in
          (RelRt.size v, sumAmt)
        end

      val (c0, s0) = viewStats view0

      fun stepBatch (b : UcData.uc7_batch,
                     (curView : {amount : real, custId : int, orderId : int, priority : int, segment : string}
                                  relation fd (custId -> segment; orderId -> amount, custId, priority),
                      revHist)) =
        let
          val insList = List.mapPartial (fn d => if #sign d = 1 then SOME (#order d) else NONE) (#orderDeltas b)
          val delList = List.mapPartial (fn d => if #sign d = ~1 then SOME (#order d) else NONE) (#orderDeltas b)
          val insAll : UcData.uc7_order relation key (orderId) = RelRt.fromRows ordSpec insList
          val delAll : UcData.uc7_order relation key (orderId) = RelRt.fromRows ordSpec delList
          val insRel = select insAll (priority <= 2)
          val delRel = select delAll (priority <= 2)
          val insView = equijoin insRel custActive on (custId = custId)
          val delView = equijoin delRel custActive on (custId = custId)
          val nextView = (curView difference delView) union insView
          val (cnt, tot) = viewStats nextView
          val hRow = {batchId = #batchId b, rowCount = cnt, totalSum = tot}
        in
          (nextView, hRow :: revHist)
        end

      val initHist = [{batchId = 0, rowCount = c0, totalSum = s0}]
      val (finalView, revHist) = List.foldl stepBatch (view0, initHist) UcData.uc7Batches
      val historyRows = List.rev revHist

      val ivmGrp = groupby finalView by (segment) {
        orderCount = count,
        totalAmount = sum amount
      }
    in
      [
        (UcContract.uc07Ivm,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc07Ivm,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#segment r), V6Parity.intCell (#orderCount r),
              V6Parity.realCell (#totalAmount r)]) (RelRt.toRows ivmGrp)
         }),
        (UcContract.uc07History,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc07History,
           rows = List.map (fn r =>
             [V6Parity.intCell (#batchId r), V6Parity.intCell (#rowCount r),
              V6Parity.realCell (#totalSum r)]) historyRows
         })
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  fun runUc8 () : (string * ParityHarness.table) list =
    let
      type uc8_row = {
        instId : int,
        rating : UcData.credit_rating,
        weight : Rational.t,
        spreadMid : real,
        maturity : CivilDate.t,
        ruleTerm : Term.t
      }
      val instRows : uc8_row list =
        List.map (fn r => {
          instId = #instId r,
          rating = #rating r,
          weight = #weight r,
          spreadMid = BigFloat.toReal (BigFloat.ToNearestEven, RealBall.mid (#spreadBall r)),
          maturity = #maturity r,
          ruleTerm = #ruleTerm r
        }) UcData.uc8Instruments
      val insts : uc8_row relation key (instId) =
        RelRt.fromRows (RelRt.specOf (relation [] : uc8_row relation key (instId))) instRows
      val meta : UcData.uc8_rating_meta relation key (rating) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc8_rating_meta relation key (rating)))
          UcData.uc8RatingMeta

      val minWeight = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)
      val filt = select insts (Rational.> (weight, minWeight))
      val joined = equijoin filt meta on (rating = rating)
      val ordered = RelRt.orderBy [fn (a, b) => Int.compare (#instId a, #instId b)] joined
    in
      [
        (UcContract.uc08Domains,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc08Domains,
           rows = List.map (fn r =>
             [
               V6Parity.intCell (#instId r),
               V6Parity.stringCell (UcData.creditRatingToString (#rating r)),
               V6Parity.stringCell (Rational.toString (#weight r)),
               V6Parity.realCell (#spreadMid r),
               dateCell (#maturity r),
               V6Parity.stringCell (UcData.showTerm (#ruleTerm r)),
               V6Parity.boolCell (#investmentGrade r)
             ]) (RelRt.orderedToList ordered)
         })
      ]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  fun runUc10 () : (string * ParityHarness.table) list =
    let
      val validRel : UcData.uc10_row relation
          key (zip, dept, empId, course, room)
          fd (zip -> city, state; dept, empId -> salary; course, room -> slot) =
        RelRt.fromRows
          (RelRt.specOf (relation [] : UcData.uc10_row relation
            key (zip, dept, empId, course, room)
            fd (zip -> city, state; dept, empId -> salary; course, room -> slot)))
          UcData.uc10ValidRows

      (* Compile-time Darwen projection in V6 *)
      val projNoSlot = project validRel {zip, city, dept, empId, salary, course, room, slot}
      val projFds =
        FdSet.propagateProject {
          universe = FdSet.setFromList UcData.uc10Attrs,
          keep = FdSet.setFromList ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"],
          fds = UcData.uc10TargetFds
        }
      val cands =
        FdSet.candidateKeys {
          universe = FdSet.setFromList ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"],
          fds = projFds,
          maxKeys = 16
        }
      val expectedKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val check1 =
        FdSet.setEqual
          (FdSet.closure (UcData.uc10TargetFds, FdSet.setFromList ["zip"]),
           FdSet.setFromList ["zip", "city", "state"])
      val check2 =
        List.exists (fn k => FdSet.setEqual (k, expectedKey)) cands
        andalso not (List.null (#fds (RelRt.specOf projNoSlot)))
      val check3 =
        not (FdSet.isBcnf {
          universe = FdSet.setFromList UcData.uc10Attrs,
          fds = UcData.uc10TargetFds
        })
      val zipFds =
        FdSet.propagateProject {
          universe = FdSet.setFromList UcData.uc10Attrs,
          keep = FdSet.setFromList ["zip", "city", "state"],
          fds = UcData.uc10TargetFds
        }
      val check4 =
        FdSet.isBcnf {
          universe = FdSet.setFromList ["zip", "city", "state"],
          fds = zipFds
        }
      val check5 =
        not (Option.isSome (FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ValidRows))
      val check6 =
        Option.isSome (FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows)

      val fdChecks =
        relation [
          {checkName = "closure_zip",         passed = check1, detail = "zip+ = {zip,city,state}"},
          {checkName = "project_key_synth",   passed = check2, detail = "candidate key {zip,dept,empId,course,room}"},
          {checkName = "bcnf_full_false",     passed = check3, detail = "full relation not in BCNF"},
          {checkName = "bcnf_zip_true",       passed = check4, detail = "{zip,city,state} is BCNF"},
          {checkName = "verify_valid_none",   passed = check5, detail = "valid rows satisfy FDs"},
          {checkName = "verify_violating_some", passed = check6, detail = "violating row detected"}
        ] key (checkName)

      val bcnfRel = project validRel {zip, city, state, dept, empId, salary}
    in
      [
        (UcContract.uc10Fd,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc10Fd,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#checkName r), V6Parity.boolCell (#passed r),
              V6Parity.stringCell (#detail r)]) (RelRt.toRows fdChecks)
         }),
        (UcContract.uc10Bcnf,
         UcContract.makeTable {
           variant = "V6",
           workload = UcContract.uc10Bcnf,
           rows = List.map (fn r =>
             [V6Parity.stringCell (#zip r), V6Parity.stringCell (#city r),
              V6Parity.stringCell (#state r), V6Parity.stringCell (#dept r),
              V6Parity.intCell (#empId r), V6Parity.realCell (#salary r)])
             (RelRt.toRows bcnfRel)
         })
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & Pushdown Probe                *)
  (* ================================================================ *)

  fun runUc12 () : (string * ParityHarness.table) list * UcContract.pushdown_telemetry list =
    let
      (* UC12a *)
      val ds20k = UcData.uc12aDataset 20000
      val sqlRows12a =
        List.map (fn r => [
          SqliteValue.Int (Int64.fromInt (#id r)),
          SqliteValue.Int (Int64.fromInt (#bucket r)),
          SqliteValue.Text (#code r),
          SqliteValue.Real (#valReal r)
        ]) ds20k

      val loaded12a =
        Sqlite.withMemory (fn db =>
          (SqliteBridge.writeTable db {
             table = "items",
             columns = [("id", "int"), ("bucket", "int"), ("code", "string"), ("valReal", "real")],
             rows = sqlRows12a,
             dropIfExists = true
           };
           SqliteBridge.loadTable db "items"))

      val rows12a : UcData.uc12a_row list =
        List.map (fn cols =>
          case cols of
            [idV, bV, cV, vV] => {
              id = sqlColInt idV,
              bucket = sqlColInt bV,
              code = sqlColText cV,
              valReal = sqlColReal vV
            }
          | _ => raise Fail "UcV6: invalid uc12a SQLite row") (#rows loaded12a)

      val rel12a : UcData.uc12a_row relation key (id) =
        RelRt.fromRows (RelRt.specOf (relation [] : UcData.uc12a_row relation key (id))) rows12a

      val grp12a =
        groupby (select rel12a (id mod 2 = 0)) by (bucket) {
          rowCount = count,
          totalVal = sum valReal
        }

      (* UC12b *)
      val dbPath = "/tmp/rune_uc12b_v6.sqlite"
      val info = UcData.buildUc12bDb dbPath
      val totalDbRows = #nFacts info + #nDims info

      type uc12b_dim = {dim_id : int, region : string, dim_cat : string, weight : real}
      type uc12b_fact = {fact_id : int, dim_id : int, amount : real, qty : int, tag : string}

      fun loadDimsAndFacts (counter : SqliteBridge.step_counter) =
        Sqlite.withDb dbPath (fn db =>
          let
            val dimsTbl = SqliteBridge.loadTableCounted counter db "dims"
            val factsTbl = SqliteBridge.loadTableCounted counter db "facts"
            val dimsList : uc12b_dim list =
              List.map (fn cols =>
                case cols of
                  [dId, reg, cat, w] => {
                    dim_id = sqlColInt dId,
                    region = sqlColText reg,
                    dim_cat = sqlColText cat,
                    weight = sqlColReal w
                  }
                | _ => raise Fail "UcV6: invalid uc12b dim row") (#rows dimsTbl)
            val factsList : uc12b_fact list =
              List.map (fn cols =>
                case cols of
                  [fId, dId, amt, q, tg] => {
                    fact_id = sqlColInt fId,
                    dim_id = sqlColInt dId,
                    amount = sqlColReal amt,
                    qty = sqlColInt q,
                    tag = sqlColText tg
                  }
                | _ => raise Fail "UcV6: invalid uc12b fact row") (#rows factsTbl)
          in
            (dimsList, factsList)
          end)

      val cntPush = SqliteBridge.newCounter ()
      val (dimsL1, factsL1) = loadDimsAndFacts cntPush
      val fetchedPush = SqliteBridge.fetchedRows cntPush

      val dimsRel1 : uc12b_dim relation key (dim_id) =
        RelRt.fromRows (RelRt.specOf (relation [] : uc12b_dim relation key (dim_id))) dimsL1
      val factsRel1 : uc12b_fact relation key (fact_id) =
        RelRt.fromRows (RelRt.specOf (relation [] : uc12b_fact relation key (fact_id))) factsL1

      val pushJoined =
        equijoin (select factsRel1 (amount > 50.0)) (select dimsRel1 (dim_cat = "Hardware")) on (dim_id = dim_id)
      val pushExt = extend pushJoined {line_amt = amount * weight}
      val pushGrp = groupby pushExt by (region) {n_facts = count, total_amt = sum line_amt}
      val pushOrd = RelRt.take 10 (RelRt.orderBy [fn (a, b) => Real.compare (#total_amt b, #total_amt a)] pushGrp)

      val cntHyb = SqliteBridge.newCounter ()
      val (dimsL2, factsL2) = loadDimsAndFacts cntHyb
      val fetchedHyb = SqliteBridge.fetchedRows cntHyb

      val dimsRel2 : uc12b_dim relation key (dim_id) =
        RelRt.fromRows (RelRt.specOf (relation [] : uc12b_dim relation key (dim_id))) dimsL2
      val factsRel2 : uc12b_fact relation key (fact_id) =
        RelRt.fromRows (RelRt.specOf (relation [] : uc12b_fact relation key (fact_id))) factsL2

      val hybFacts =
        select factsRel2 (amount > 50.0 andalso (tag = "A" orelse Real.round amount mod 3 = 0))
      val hybJoined = equijoin hybFacts (select dimsRel2 (dim_cat = "Hardware")) on (dim_id = dim_id)
      val hybExt = extend hybJoined {line_amt = amount * weight}
      val hybGrp = groupby hybExt by (region) {n_facts = count, total_amt = sum line_amt}
      val hybOrd = RelRt.take 10 (RelRt.orderBy [fn (a, b) => Real.compare (#total_amt b, #total_amt a)] hybGrp)

      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())

      val telems : UcContract.pushdown_telemetry list = [
        {
          variant = "V6",
          workload = UcContract.uc12bPushdown,
          totalDbRows = totalDbRows,
          fetchedRows = fetchedPush,
          pushedDown = false,
          notes = "V6 RelRt has no SQL pushdown; eagerly loads full dims+facts via SqliteBridge"
        },
        {
          variant = "V6",
          workload = UcContract.uc12bHybrid,
          totalDbRows = totalDbRows,
          fetchedRows = fetchedHyb,
          pushedDown = false,
          notes = "V6 RelRt eagerly loads full dims+facts via SqliteBridge before SML UDF predicate"
        }
      ]
    in
      (
        [
          (UcContract.uc12aRoundtrip,
           UcContract.makeTable {
             variant = "V6",
             workload = UcContract.uc12aRoundtrip,
             rows = List.map (fn r =>
               [V6Parity.intCell (#bucket r), V6Parity.intCell (#rowCount r),
                V6Parity.realCell (#totalVal r)]) (RelRt.toRows grp12a)
           }),
          (UcContract.uc12bPushdown,
           UcContract.makeTable {
             variant = "V6",
             workload = UcContract.uc12bPushdown,
             rows = List.map (fn r =>
               [V6Parity.stringCell (#region r), V6Parity.intCell (#n_facts r),
                V6Parity.realCell (#total_amt r)]) (RelRt.orderedToList pushOrd)
           }),
          (UcContract.uc12bHybrid,
           UcContract.makeTable {
             variant = "V6",
             workload = UcContract.uc12bHybrid,
             rows = List.map (fn r =>
               [V6Parity.stringCell (#region r), V6Parity.intCell (#n_facts r),
                V6Parity.realCell (#total_amt r)]) (RelRt.orderedToList hybOrd)
           })
        ],
        telems
      )
    end

  fun report () : UcContract.variant_report =
    let
      val uc1 = runUc1 ()
      val uc2 = runUc2 ()
      val uc3 = runUc3 ()
      val uc4 = runUc4 ()
      val uc5 = runUc5 ()
      val uc6 = runUc6 ()
      val uc7 = runUc7 ()
      val uc8 = runUc8 ()
      val uc10 = runUc10 ()
      val (uc12, telems) = runUc12 ()
      val tables = uc1 @ uc2 @ uc3 @ uc4 @ uc5 @ uc6 @ uc7 @ uc8 @ uc10 @ uc12
    in
      {
        result = {variant = "V6", tables = tables},
        skipped = [],
        pushdowns = telems
      }
    end

  fun run () : ParityHarness.table list =
    let
      val rep = report ()
    in
      List.map #2 (#tables (#result rep))
    end
end
