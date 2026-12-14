(* UC1..UC8, UC10, UC12a, UC12b workloads implemented for V9
   (V9Hybrid: V9Rel over --experimental-records (#lab, {r with ...},
    {r where ...}, r \ {...}, r1 ++ r2, _ordHash, order type),
    V9Wcoj for UC6, V9Ivm for UC7, and V9Plan SQLite pushdown for UC12a/UC12b). *)

fun v9CivilDateHash (d : CivilDate.t) : word = #hash OrdHash.civilDate d
order type CivilDate.t = CivilDate.compare and v9CivilDateHash

fun v9RationalHash (q : Rational.t) : word = #hash OrdHash.rational q
order type Rational.t = Rational.compare and v9RationalHash

fun v9TermHash (t : Term.t) : word = #hash UcData.termOrdHash t
order type Term.t = Term.compare and v9TermHash

structure UcV9 =
struct
  infix 0 |>
  fun x |> f = f x

  val variantName = "V9"

  (* ---- Polymorphic Record & Spec Helpers ---- *)

  fun mkKey name attrs get = V9Rel.key name attrs get _ordHash

  fun mkSpec (name, policy, keys, cols, fds) =
    V9Rel.makeSpec {
      name = SOME name,
      policy = policy,
      keys = keys,
      rowEqual = NONE,
      columns = cols,
      fds = fds
    }

  fun dateCol (name : string, get : 'r -> CivilDate.t) : 'r V9Rel.col_desc =
    V9Rel.Col.custom {
      name = name,
      ty = "date",
      toCell = fn r => ParityHarness.CDate (CivilDate.toRataDie (get r)),
      toText = fn r => SOME (CalendarFormat.toIsoDate (get r)),
      toReal = NONE,
      toSql = fn r => SqliteValue.Int (Int64.fromInt (CivilDate.toRataDie (get r)))
    }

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

  fun makeOrderedTable (workload : string, toRow : 'r -> ParityHarness.cell list, ord : 'r V9Rel.ordered)
                       : ParityHarness.table =
    UcContract.makeTable {
      variant = variantName,
      workload = workload,
      rows = List.map toRow (V9Rel.orderedToList ord)
    }

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division                       *)
  (* ================================================================ *)

  fun runUc1 () : (string * ParityHarness.table) list =
    let
      val kEmpId = mkKey "empId" ["empId"] #empId
      val empSpec = mkSpec ("uc1_emps", V9Rel.EagerHash, [V9Rel.anyKey kEmpId], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.string ("empName", #empName),
        V9Rel.Col.int ("deptId", #deptId),
        V9Rel.Col.real ("salary", #salary),
        V9Rel.Col.bool ("active", #active)
      ], [(["empId"], ["empName", "deptId", "salary", "active"])])
      val empsRel = V9Rel.fromList empSpec UcData.uc1Emps

      val kDeptId = mkKey "deptId" ["deptId"] #deptId
      val deptSpec = mkSpec ("uc1_depts", V9Rel.EagerHash, [V9Rel.anyKey kDeptId], [
        V9Rel.Col.int ("deptId", #deptId),
        V9Rel.Col.string ("deptName", #deptName),
        V9Rel.Col.real ("budget", #budget)
      ], [(["deptId"], ["deptName", "budget"])])
      val deptsRel = V9Rel.fromList deptSpec UcData.uc1Depts

      val kAssign = mkKey "emp_proj" ["empId", "projId"] (fn r => (#empId r, #projId r))
      val assignSpec = mkSpec ("uc1_assign", V9Rel.EagerHash, [V9Rel.anyKey kAssign], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.int ("projId", #projId),
        V9Rel.Col.int ("hours", #hours)
      ], [])
      val assignRel = V9Rel.fromList assignSpec UcData.uc1Assignments

      val kProjId = mkKey "projId" ["projId"] #projId
      val engProjSpec = mkSpec ("uc1_eng_proj", V9Rel.EagerHash, [V9Rel.anyKey kProjId], [
        V9Rel.Col.int ("projId", #projId)
      ], [])
      val engProjRel = V9Rel.fromList engProjSpec UcData.uc1EngProjects

      (* uc01_ra *)
      val activeEmps = V9Rel.select #active empsRel
      val kJoinedId = mkKey "empId" ["empId"] #empId
      val joinedSpec = mkSpec ("uc1_joined", V9Rel.EagerHash, [V9Rel.anyKey kJoinedId], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.string ("empName", #empName),
        V9Rel.Col.int ("deptId", #deptId),
        V9Rel.Col.real ("salary", #salary),
        V9Rel.Col.bool ("active", #active),
        V9Rel.Col.string ("deptName", #deptName),
        V9Rel.Col.real ("budget", #budget)
      ], [])
      val empDept = V9Rel.naturalJoin {
        leftKey = #deptId,
        rightKey = #deptId,
        dict = _ordHash,
        commonAttrs = ["deptId"],
        spec = joinedSpec,
        merge = fn (e, d) => e ++ (d \ {deptId})
      } (activeEmps, deptsRel)

      val kExtId = mkKey "empId" ["empId"] #empId
      val extSpec = mkSpec ("uc1_ext", V9Rel.EagerHash, [V9Rel.anyKey kExtId], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.string ("empName", #empName),
        V9Rel.Col.int ("deptId", #deptId),
        V9Rel.Col.real ("salary", #salary),
        V9Rel.Col.bool ("active", #active),
        V9Rel.Col.string ("deptName", #deptName),
        V9Rel.Col.real ("budget", #budget),
        V9Rel.Col.real ("totalComp", #totalComp)
      ], [])
      val extended = V9Rel.extend {
        newAttr = "totalComp",
        deps = ["salary", "budget"],
        spec = extSpec,
        f = fn r => {r with totalComp = #salary r + 0.01 * #budget r}
      } empDept

      val kRaId = mkKey "empId" ["empId"] #empId
      val raSpec = mkSpec (UcContract.uc01Ra, V9Rel.EagerHash, [V9Rel.anyKey kRaId], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.string ("empName", #empName),
        V9Rel.Col.string ("deptName", #deptName),
        V9Rel.Col.real ("totalComp", #totalComp)
      ], [])
      val raRel = V9Rel.project {
        keep = ["empId", "empName", "deptName", "totalComp"],
        spec = SOME raSpec,
        proj = fn r => {empId = #empId r, empName = #empName r, deptName = #deptName r, totalComp = #totalComp r}
      } extended

      (* Polymorphic emp projection helper *)
      fun projEmpName r = {empId = #empId r, empName = #empName r}
      fun mkEmpNameSpec name =
        let val k = mkKey "empId" ["empId"] #empId
        in mkSpec (name, V9Rel.EagerHash, [V9Rel.anyKey k], [
             V9Rel.Col.int ("empId", #empId),
             V9Rel.Col.string ("empName", #empName)
           ], [])
        end

      val semiRel = V9Rel.project {
        keep = ["empId", "empName"],
        spec = SOME (mkEmpNameSpec UcContract.uc01Semijoin),
        proj = projEmpName
      } (V9Rel.semijoin #empId #empId _ordHash (empsRel, assignRel))

      val antiRel = V9Rel.project {
        keep = ["empId", "empName"],
        spec = SOME (mkEmpNameSpec UcContract.uc01Antijoin),
        proj = projEmpName
      } (V9Rel.antijoin #empId #empId _ordHash (empsRel, assignRel))

      (* uc01_setops: symmetric difference *)
      fun mkSkillSpec name =
        let val k = mkKey "emp_tag" ["empId", "tag"] (fn r => (#empId r, #tag r))
        in mkSpec (name, V9Rel.EagerHash, [V9Rel.anyKey k], [
             V9Rel.Col.int ("empId", #empId),
             V9Rel.Col.string ("tag", #tag)
           ], [])
        end
      val teamARel = V9Rel.fromList (mkSkillSpec "teamA") UcData.uc1SkillTeamA
      val teamBRel = V9Rel.fromList (mkSkillSpec "teamB") UcData.uc1SkillTeamB
      val symDiffRel = V9Rel.difference (V9Rel.union (teamARel, teamBRel), V9Rel.intersect (teamARel, teamBRel))

      (* uc01_divide *)
      val kEp = mkKey "ep" ["empId", "projId"] (fn r => (#empId r, #projId r))
      val epSpec = mkSpec ("uc1_ep", V9Rel.EagerHash, [V9Rel.anyKey kEp], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.int ("projId", #projId)
      ], [])
      val epRel = V9Rel.project {
        keep = ["empId", "projId"],
        spec = SOME epSpec,
        proj = fn r => r \ {hours}
      } assignRel
      val kDivEmp = mkKey "empId" ["empId"] #empId
      val divEmpSpec = mkSpec ("uc1_div_emp", V9Rel.EagerHash, [V9Rel.anyKey kDivEmp], [
        V9Rel.Col.int ("empId", #empId)
      ], [])
      val divWinners = V9Rel.divide {
        groupKey = #empId,
        groupDict = _ordHash,
        matchKey = #projId,
        divKey = #projId,
        matchDict = _ordHash,
        spec = divEmpSpec,
        mkRow = fn r => {empId = #empId r}
      } (epRel, engProjRel)
      val kDivJoin = mkKey "empId" ["empId"] #empId
      val divJoinSpec = mkSpec ("uc1_div_join", V9Rel.EagerHash, [V9Rel.anyKey kDivJoin], [
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.string ("empName", #empName),
        V9Rel.Col.int ("deptId", #deptId),
        V9Rel.Col.real ("salary", #salary),
        V9Rel.Col.bool ("active", #active)
      ], [])
      val divJoined = V9Rel.equijoinOn {
        leftKey = #empId,
        rightKey = #empId,
        dict = _ordHash,
        eqPairs = [("empId", "empId")],
        spec = divJoinSpec,
        merge = fn (w, e) => w ++ (e \ {empId})
      } (divWinners, empsRel)
      val divRel = V9Rel.project {
        keep = ["empId", "empName"],
        spec = SOME (mkEmpNameSpec UcContract.uc01Divide),
        proj = projEmpName
      } divJoined
    in
      [
        (UcContract.uc01Ra, V9Rel.toCanonical {workload = UcContract.uc01Ra} raRel),
        (UcContract.uc01Semijoin, V9Rel.toCanonical {workload = UcContract.uc01Semijoin} semiRel),
        (UcContract.uc01Antijoin, V9Rel.toCanonical {workload = UcContract.uc01Antijoin} antiRel),
        (UcContract.uc01SetOps, V9Rel.toCanonical {workload = UcContract.uc01SetOps} symDiffRel),
        (UcContract.uc01Divide, V9Rel.toCanonical {workload = UcContract.uc01Divide} divRel)
      ]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  fun runUc2 () : (string * ParityHarness.table) list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams

      val kReg = mkKey "r_regionkey" ["r_regionkey"] #r_regionkey
      val regSpec = mkSpec ("region", V9Rel.EagerHash, [V9Rel.anyKey kReg], [
        V9Rel.Col.int ("r_regionkey", #r_regionkey),
        V9Rel.Col.string ("r_name", #r_name)
      ], [])
      val regionsRel = V9Rel.fromList regSpec (#regions d)

      val kNat = mkKey "n_nationkey" ["n_nationkey"] #n_nationkey
      val natSpec = mkSpec ("nation", V9Rel.EagerHash, [V9Rel.anyKey kNat], [
        V9Rel.Col.int ("n_nationkey", #n_nationkey),
        V9Rel.Col.string ("n_name", #n_name),
        V9Rel.Col.int ("n_regionkey", #n_regionkey)
      ], [])
      val nationsRel = V9Rel.fromList natSpec (#nations d)

      val kSup = mkKey "s_suppkey" ["s_suppkey"] #s_suppkey
      val supSpec = mkSpec ("supplier", V9Rel.EagerHash, [V9Rel.anyKey kSup], [
        V9Rel.Col.int ("s_suppkey", #s_suppkey),
        V9Rel.Col.string ("s_name", #s_name),
        V9Rel.Col.int ("s_nationkey", #s_nationkey),
        V9Rel.Col.real ("s_acctbal", #s_acctbal)
      ], [])
      val suppliersRel = V9Rel.fromList supSpec (#suppliers d)

      val kCust = mkKey "c_custkey" ["c_custkey"] #c_custkey
      val custSpec = mkSpec ("customer", V9Rel.EagerHash, [V9Rel.anyKey kCust], [
        V9Rel.Col.int ("c_custkey", #c_custkey),
        V9Rel.Col.string ("c_name", #c_name),
        V9Rel.Col.int ("c_nationkey", #c_nationkey),
        V9Rel.Col.string ("c_mktsegment", #c_mktsegment),
        V9Rel.Col.real ("c_acctbal", #c_acctbal)
      ], [])
      val customersRel = V9Rel.fromList custSpec (#customers d)

      val kPart = mkKey "p_partkey" ["p_partkey"] #p_partkey
      val partSpec = mkSpec ("part", V9Rel.EagerHash, [V9Rel.anyKey kPart], [
        V9Rel.Col.int ("p_partkey", #p_partkey),
        V9Rel.Col.string ("p_name", #p_name),
        V9Rel.Col.string ("p_type", #p_type),
        V9Rel.Col.int ("p_size", #p_size),
        V9Rel.Col.real ("p_retailprice", #p_retailprice)
      ], [])
      val partsRel = V9Rel.fromList partSpec (#parts d)

      val kPs = mkKey "ps_key" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val psSpec = mkSpec ("partsupp", V9Rel.EagerHash, [V9Rel.anyKey kPs], [
        V9Rel.Col.int ("ps_partkey", #ps_partkey),
        V9Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V9Rel.Col.int ("ps_availqty", #ps_availqty),
        V9Rel.Col.real ("ps_supplycost", #ps_supplycost)
      ], [])
      val psRel = V9Rel.fromList psSpec (#partsupps d)

      val kOrd = mkKey "o_orderkey" ["o_orderkey"] #o_orderkey
      val ordSpec = mkSpec ("orders", V9Rel.EagerHash, [V9Rel.anyKey kOrd], [
        V9Rel.Col.int ("o_orderkey", #o_orderkey),
        V9Rel.Col.int ("o_custkey", #o_custkey),
        V9Rel.Col.string ("o_orderstatus", #o_orderstatus),
        V9Rel.Col.real ("o_totalprice", #o_totalprice),
        dateCol ("o_orderdate", #o_orderdate),
        V9Rel.Col.int ("o_shippriority", #o_shippriority)
      ], [])
      val ordsRel = V9Rel.fromList ordSpec (#orders d)

      val kLine = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val lineSpec = mkSpec ("lineitem", V9Rel.EagerHash, [V9Rel.anyKey kLine], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.int ("l_partkey", #l_partkey),
        V9Rel.Col.int ("l_suppkey", #l_suppkey),
        V9Rel.Col.int ("l_linenumber", #l_linenumber),
        V9Rel.Col.real ("l_quantity", #l_quantity),
        V9Rel.Col.real ("l_extendedprice", #l_extendedprice),
        V9Rel.Col.real ("l_discount", #l_discount),
        V9Rel.Col.real ("l_tax", #l_tax),
        V9Rel.Col.string ("l_returnflag", #l_returnflag),
        V9Rel.Col.string ("l_linestatus", #l_linestatus),
        dateCol ("l_shipdate", #l_shipdate),
        dateCol ("l_commitdate", #l_commitdate),
        dateCol ("l_receiptdate", #l_receiptdate)
      ], [])
      val linesRel = V9Rel.fromList lineSpec (#lineitems d)

      (* ---- uc02_q1 ---- *)
      val q1Filt = V9Rel.select (fn l => CivilDate.compare (#l_shipdate l, #q1MaxShipDate p) <> GREATER) linesRel
      val kQ1 = mkKey "rf_ls" ["l_returnflag", "l_linestatus"] (fn r => (#l_returnflag r, #l_linestatus r))
      val q1Spec = mkSpec (UcContract.uc02Q1, V9Rel.EagerHash, [V9Rel.anyKey kQ1], [
        V9Rel.Col.string ("l_returnflag", #l_returnflag),
        V9Rel.Col.string ("l_linestatus", #l_linestatus),
        V9Rel.Col.real ("sum_qty", #sum_qty),
        V9Rel.Col.real ("sum_base_price", #sum_base_price),
        V9Rel.Col.real ("sum_disc_price", #sum_disc_price),
        V9Rel.Col.real ("sum_charge", #sum_charge),
        V9Rel.Col.real ("avg_qty", #avg_qty),
        V9Rel.Col.real ("avg_price", #avg_price),
        V9Rel.Col.real ("avg_disc", #avg_disc),
        V9Rel.Col.int ("count_order", #count_order)
      ], [])
      val q1FinalRel = V9Rel.groupBy {
        by = fn l => (#l_returnflag l, #l_linestatus l),
        byAttrs = ["l_returnflag", "l_linestatus"],
        aggAttrs = ["sum_qty", "sum_base_price", "sum_disc_price", "sum_charge",
                    "avg_qty", "avg_price", "avg_disc", "count_order"],
        dict = _ordHash,
        spec = q1Spec,
        build = fn ((rf, ls), rs) =>
          let
            val cnt = V9Rel.Agg.run V9Rel.Agg.count rs
            val sq = V9Rel.Agg.run (V9Rel.Agg.sumReal #l_quantity) rs
            val sbp = V9Rel.Agg.run (V9Rel.Agg.sumReal #l_extendedprice) rs
            val sdp = V9Rel.Agg.run (V9Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs
            val sc = V9Rel.Agg.run (V9Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r) * (1.0 + #l_tax r))) rs
            val sd = V9Rel.Agg.run (V9Rel.Agg.sumReal #l_discount) rs
            val n = Real.fromInt cnt
          in
            {
              l_returnflag = rf,
              l_linestatus = ls,
              sum_qty = sq,
              sum_base_price = sbp,
              sum_disc_price = sdp,
              sum_charge = sc,
              avg_qty = sq / n,
              avg_price = sbp / n,
              avg_disc = sd / n,
              count_order = cnt
            }
          end
      } q1Filt
      val q1Ord = V9Rel.orderBy (fn r => (#l_returnflag r, #l_linestatus r)) _ordHash q1FinalRel
      val q1Table = makeOrderedTable (UcContract.uc02Q1, fn r => [
        ParityHarness.CStr (#l_returnflag r),
        ParityHarness.CStr (#l_linestatus r),
        ParityHarness.CReal (#sum_qty r),
        ParityHarness.CReal (#sum_base_price r),
        ParityHarness.CReal (#sum_disc_price r),
        ParityHarness.CReal (#sum_charge r),
        ParityHarness.CReal (#avg_qty r),
        ParityHarness.CReal (#avg_price r),
        ParityHarness.CReal (#avg_disc r),
        ParityHarness.CInt (IntInf.fromInt (#count_order r))
      ], q1Ord)

      (* ---- uc02_q3 ---- *)
      val q3Custs = V9Rel.select (fn c => #c_mktsegment c = #q3Segment p) customersRel
      val q3Ords = V9Rel.select (fn o1 => CivilDate.compare (#o_orderdate o1, #q3Date p) = LESS) ordsRel
      val kQ3Co = mkKey "o_orderkey" ["o_orderkey"] #o_orderkey
      val q3CoSpec = mkSpec ("q3_co", V9Rel.EagerHash, [V9Rel.anyKey kQ3Co], [
        V9Rel.Col.int ("o_orderkey", #o_orderkey),
        dateCol ("o_orderdate", #o_orderdate),
        V9Rel.Col.int ("o_shippriority", #o_shippriority)
      ], [])
      val q3Co = V9Rel.equijoinOn {
        leftKey = #c_custkey,
        rightKey = #o_custkey,
        dict = _ordHash,
        eqPairs = [("c_custkey", "o_custkey")],
        spec = q3CoSpec,
        merge = fn (_, o1) => {o_orderkey = #o_orderkey o1, o_orderdate = #o_orderdate o1, o_shippriority = #o_shippriority o1}
      } (q3Custs, q3Ords)
      val q3Lines = V9Rel.select (fn l => CivilDate.compare (#l_shipdate l, #q3Date p) = GREATER) linesRel
      val kQ3Col = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q3ColSpec = mkSpec ("q3_col", V9Rel.EagerHash, [V9Rel.anyKey kQ3Col], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.int ("l_linenumber", #l_linenumber),
        dateCol ("o_orderdate", #o_orderdate),
        V9Rel.Col.int ("o_shippriority", #o_shippriority),
        V9Rel.Col.real ("l_extendedprice", #l_extendedprice),
        V9Rel.Col.real ("l_discount", #l_discount)
      ], [])
      val q3JoinedRel = V9Rel.equijoinOn {
        leftKey = #o_orderkey,
        rightKey = #l_orderkey,
        dict = _ordHash,
        eqPairs = [("o_orderkey", "l_orderkey")],
        spec = q3ColSpec,
        merge = fn (co, l) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          o_orderdate = #o_orderdate co,
          o_shippriority = #o_shippriority co,
          l_extendedprice = #l_extendedprice l,
          l_discount = #l_discount l
        }
      } (q3Co, q3Lines)
      val kQ3Grp = mkKey "q3_grp" ["l_orderkey", "o_orderdate", "o_shippriority"]
                     (fn r => (#l_orderkey r, #o_orderdate r, #o_shippriority r))
      val q3GrpSpec = mkSpec (UcContract.uc02Q3, V9Rel.EagerHash, [V9Rel.anyKey kQ3Grp], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.real ("revenue", #revenue),
        dateCol ("o_orderdate", #o_orderdate),
        V9Rel.Col.int ("o_shippriority", #o_shippriority)
      ], [])
      val q3Grp = V9Rel.groupBy {
        by = fn r => (#l_orderkey r, #o_orderdate r, #o_shippriority r),
        byAttrs = ["l_orderkey", "o_orderdate", "o_shippriority"],
        aggAttrs = ["revenue"],
        dict = _ordHash,
        spec = q3GrpSpec,
        build = fn ((okey, odate, prio), rs) => {
          l_orderkey = okey,
          revenue = V9Rel.Agg.run (V9Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs,
          o_orderdate = odate,
          o_shippriority = prio
        }
      } q3JoinedRel
      val q3Ord = V9Rel.head 10 (V9Rel.orderByCmp (fn (a, b) =>
        case #compare OrdHash.realTotal (#revenue b, #revenue a) of
          EQUAL =>
            (case CivilDate.compare (#o_orderdate a, #o_orderdate b) of
               EQUAL => Int.compare (#l_orderkey a, #l_orderkey b)
             | ord => ord)
        | ord => ord) q3Grp)
      val q3Table = makeOrderedTable (UcContract.uc02Q3, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#l_orderkey r)),
        ParityHarness.CReal (#revenue r),
        ParityHarness.CDate (CivilDate.toRataDie (#o_orderdate r)),
        ParityHarness.CInt (IntInf.fromInt (#o_shippriority r))
      ], q3Ord)

      (* ---- uc02_q5 ---- *)
      val q5Reg = V9Rel.select (fn r => #r_name r = #q5Region p) regionsRel
      val kQ5Nat = mkKey "n_nationkey" ["n_nationkey"] #n_nationkey
      val q5NatSpec = mkSpec ("q5_nat", V9Rel.EagerHash, [V9Rel.anyKey kQ5Nat], [
        V9Rel.Col.int ("n_nationkey", #n_nationkey),
        V9Rel.Col.string ("n_name", #n_name)
      ], [])
      val q5Nats = V9Rel.equijoinOn {
        leftKey = #r_regionkey,
        rightKey = #n_regionkey,
        dict = _ordHash,
        eqPairs = [("r_regionkey", "n_regionkey")],
        spec = q5NatSpec,
        merge = fn (_, n) => {n_nationkey = #n_nationkey n, n_name = #n_name n}
      } (q5Reg, nationsRel)
      val kQ5Cust = mkKey "c_custkey" ["c_custkey"] #c_custkey
      val q5CustSpec = mkSpec ("q5_cust", V9Rel.EagerHash, [V9Rel.anyKey kQ5Cust], [
        V9Rel.Col.int ("c_custkey", #c_custkey),
        V9Rel.Col.int ("n_nationkey", #n_nationkey),
        V9Rel.Col.string ("n_name", #n_name)
      ], [])
      val q5Custs = V9Rel.equijoinOn {
        leftKey = #n_nationkey,
        rightKey = #c_nationkey,
        dict = _ordHash,
        eqPairs = [("n_nationkey", "c_nationkey")],
        spec = q5CustSpec,
        merge = fn (n, c) => {c_custkey = #c_custkey c, n_nationkey = #n_nationkey n, n_name = #n_name n}
      } (q5Nats, customersRel)
      val q5Ords = V9Rel.select (fn o1 =>
        CivilDate.compare (#o_orderdate o1, #q5StartDate p) <> LESS andalso
        CivilDate.compare (#o_orderdate o1, #q5EndDate p) = LESS) ordsRel
      val kQ5Co = mkKey "o_orderkey" ["o_orderkey"] #o_orderkey
      val q5CoSpec = mkSpec ("q5_co", V9Rel.EagerHash, [V9Rel.anyKey kQ5Co], [
        V9Rel.Col.int ("o_orderkey", #o_orderkey),
        V9Rel.Col.int ("n_nationkey", #n_nationkey),
        V9Rel.Col.string ("n_name", #n_name)
      ], [])
      val q5Co = V9Rel.equijoinOn {
        leftKey = #c_custkey,
        rightKey = #o_custkey,
        dict = _ordHash,
        eqPairs = [("c_custkey", "o_custkey")],
        spec = q5CoSpec,
        merge = fn (c, o1) => {o_orderkey = #o_orderkey o1, n_nationkey = #n_nationkey c, n_name = #n_name c}
      } (q5Custs, q5Ords)
      val kQ5Line = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q5LineSpec = mkSpec ("q5_col", V9Rel.EagerHash, [V9Rel.anyKey kQ5Line], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.int ("l_linenumber", #l_linenumber),
        V9Rel.Col.int ("l_suppkey", #l_suppkey),
        V9Rel.Col.int ("n_nationkey", #n_nationkey),
        V9Rel.Col.string ("n_name", #n_name),
        V9Rel.Col.real ("l_extendedprice", #l_extendedprice),
        V9Rel.Col.real ("l_discount", #l_discount)
      ], [])
      val q5ColRel = V9Rel.equijoinOn {
        leftKey = #o_orderkey,
        rightKey = #l_orderkey,
        dict = _ordHash,
        eqPairs = [("o_orderkey", "l_orderkey")],
        spec = q5LineSpec,
        merge = fn (co, l) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          l_suppkey = #l_suppkey l,
          n_nationkey = #n_nationkey co,
          n_name = #n_name co,
          l_extendedprice = #l_extendedprice l,
          l_discount = #l_discount l
        }
      } (q5Co, linesRel)
      val q5Full = V9Rel.semijoin (fn r => (#l_suppkey r, #n_nationkey r))
                                  (fn s => (#s_suppkey s, #s_nationkey s))
                                  _ordHash (q5ColRel, suppliersRel)
      val kQ5Grp = mkKey "n_name" ["n_name"] #n_name
      val q5GrpSpec = mkSpec (UcContract.uc02Q5, V9Rel.EagerHash, [V9Rel.anyKey kQ5Grp], [
        V9Rel.Col.string ("n_name", #n_name),
        V9Rel.Col.real ("revenue", #revenue)
      ], [])
      val q5Grp = V9Rel.groupBy {
        by = #n_name,
        byAttrs = ["n_name"],
        aggAttrs = ["revenue"],
        dict = _ordHash,
        spec = q5GrpSpec,
        build = fn (nm, rs) => {
          n_name = nm,
          revenue = V9Rel.Agg.run (V9Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs
        }
      } q5Full
      val q5Ord = V9Rel.orderByCmp (fn (a, b) =>
        case #compare OrdHash.realTotal (#revenue b, #revenue a) of
          EQUAL => String.compare (#n_name a, #n_name b)
        | ord => ord) q5Grp
      val q5Table = makeOrderedTable (UcContract.uc02Q5, fn r => [
        ParityHarness.CStr (#n_name r),
        ParityHarness.CReal (#revenue r)
      ], q5Ord)

      (* ---- uc02_q9 ---- *)
      val q9Parts = V9Rel.select (fn pt => containsSubstr (#q9PartSubstr p, #p_name pt)) partsRel
      val kQ9Pps = mkKey "pps" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val q9PpsSpec = mkSpec ("q9_pps", V9Rel.EagerHash, [V9Rel.anyKey kQ9Pps], [
        V9Rel.Col.int ("ps_partkey", #ps_partkey),
        V9Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V9Rel.Col.real ("ps_supplycost", #ps_supplycost)
      ], [])
      val q9Pps = V9Rel.equijoinOn {
        leftKey = #p_partkey,
        rightKey = #ps_partkey,
        dict = _ordHash,
        eqPairs = [("p_partkey", "ps_partkey")],
        spec = q9PpsSpec,
        merge = fn (_, ps) => {ps_partkey = #ps_partkey ps, ps_suppkey = #ps_suppkey ps, ps_supplycost = #ps_supplycost ps}
      } (q9Parts, psRel)
      val kQ9PpsSup = mkKey "pps_s" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val q9PpsSupSpec = mkSpec ("q9_pps_sup", V9Rel.EagerHash, [V9Rel.anyKey kQ9PpsSup], [
        V9Rel.Col.int ("ps_partkey", #ps_partkey),
        V9Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V9Rel.Col.real ("ps_supplycost", #ps_supplycost),
        V9Rel.Col.int ("s_nationkey", #s_nationkey)
      ], [])
      val q9PpsSup = V9Rel.equijoinOn {
        leftKey = #ps_suppkey,
        rightKey = #s_suppkey,
        dict = _ordHash,
        eqPairs = [("ps_suppkey", "s_suppkey")],
        spec = q9PpsSupSpec,
        merge = fn (x, s) => {x with s_nationkey = #s_nationkey s}
      } (q9Pps, suppliersRel)
      val kQ9PpsNat = mkKey "pps_n" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val q9PpsNatSpec = mkSpec ("q9_pps_nat", V9Rel.EagerHash, [V9Rel.anyKey kQ9PpsNat], [
        V9Rel.Col.int ("ps_partkey", #ps_partkey),
        V9Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V9Rel.Col.real ("ps_supplycost", #ps_supplycost),
        V9Rel.Col.string ("nation", #nation)
      ], [])
      val q9PpsNat = V9Rel.equijoinOn {
        leftKey = #s_nationkey,
        rightKey = #n_nationkey,
        dict = _ordHash,
        eqPairs = [("s_nationkey", "n_nationkey")],
        spec = q9PpsNatSpec,
        merge = fn (x, n) => {
          ps_partkey = #ps_partkey x,
          ps_suppkey = #ps_suppkey x,
          ps_supplycost = #ps_supplycost x,
          nation = #n_name n
        }
      } (q9PpsSup, nationsRel)
      val kQ9Line = mkKey "q9_l" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q9LineSpec = mkSpec ("q9_line", V9Rel.EagerHash, [V9Rel.anyKey kQ9Line], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.int ("l_linenumber", #l_linenumber),
        V9Rel.Col.string ("nation", #nation),
        V9Rel.Col.real ("amount", #amount)
      ], [])
      val q9LineRel = V9Rel.equijoinOn {
        leftKey = fn x => (#ps_partkey x, #ps_suppkey x),
        rightKey = fn l => (#l_partkey l, #l_suppkey l),
        dict = _ordHash,
        eqPairs = [("ps_partkey", "l_partkey"), ("ps_suppkey", "l_suppkey")],
        spec = q9LineSpec,
        merge = fn (x, l) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          nation = #nation x,
          amount = #l_extendedprice l * (1.0 - #l_discount l) - #ps_supplycost x * #l_quantity l
        }
      } (q9PpsNat, linesRel)
      val kQ9Ord = mkKey "q9_lo" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q9LoSpec = mkSpec ("q9_lo", V9Rel.EagerHash, [V9Rel.anyKey kQ9Ord], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.int ("l_linenumber", #l_linenumber),
        V9Rel.Col.string ("nation", #nation),
        V9Rel.Col.int ("o_year", #o_year),
        V9Rel.Col.real ("amount", #amount)
      ], [])
      val q9LoRel = V9Rel.equijoinOn {
        leftKey = #l_orderkey,
        rightKey = #o_orderkey,
        dict = _ordHash,
        eqPairs = [("l_orderkey", "o_orderkey")],
        spec = q9LoSpec,
        merge = fn (l, o1) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          nation = #nation l,
          o_year = #year (CivilDate.toYmd (#o_orderdate o1)),
          amount = #amount l
        }
      } (q9LineRel, ordsRel)
      val kQ9Grp = mkKey "q9_grp" ["nation", "o_year"] (fn r => (#nation r, #o_year r))
      val q9GrpSpec = mkSpec (UcContract.uc02Q9, V9Rel.EagerHash, [V9Rel.anyKey kQ9Grp], [
        V9Rel.Col.string ("nation", #nation),
        V9Rel.Col.int ("o_year", #o_year),
        V9Rel.Col.real ("sum_profit", #sum_profit)
      ], [])
      val q9Grp = V9Rel.groupBy {
        by = fn r => (#nation r, #o_year r),
        byAttrs = ["nation", "o_year"],
        aggAttrs = ["sum_profit"],
        dict = _ordHash,
        spec = q9GrpSpec,
        build = fn ((nat, yr), rs) => {
          nation = nat,
          o_year = yr,
          sum_profit = V9Rel.Agg.run (V9Rel.Agg.sumReal #amount) rs
        }
      } q9LoRel
      val q9Ord = V9Rel.orderByCmp (fn (a, b) =>
        case String.compare (#nation a, #nation b) of
          EQUAL => Int.compare (#o_year b, #o_year a)
        | ord => ord) q9Grp
      val q9Table = makeOrderedTable (UcContract.uc02Q9, fn r => [
        ParityHarness.CStr (#nation r),
        ParityHarness.CInt (IntInf.fromInt (#o_year r)),
        ParityHarness.CReal (#sum_profit r)
      ], q9Ord)

      (* ---- uc02_q21 ---- *)
      val q21Nat = V9Rel.select (fn n => #n_name n = #q21Nation p) nationsRel
      val q21Sups = V9Rel.semijoin #s_nationkey #n_nationkey _ordHash (suppliersRel, q21Nat)
      val q21OrdsF = V9Rel.select (fn o1 => #o_orderstatus o1 = "F") ordsRel
      val q21Late = V9Rel.select (fn l => CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) linesRel
      val kQ21Cand = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q21CandSpec = mkSpec ("q21_cand", V9Rel.EagerHash, [V9Rel.anyKey kQ21Cand], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey),
        V9Rel.Col.int ("l_linenumber", #l_linenumber),
        V9Rel.Col.string ("s_name", #s_name)
      ], [])
      val q21CandJoin = V9Rel.equijoinOn {
        leftKey = #s_suppkey,
        rightKey = #l_suppkey,
        dict = _ordHash,
        eqPairs = [("s_suppkey", "l_suppkey")],
        spec = q21CandSpec,
        merge = fn (s, l) => {l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l, s_name = #s_name s}
      } (q21Sups, q21Late)
      val q21CandRel = V9Rel.semijoin #l_orderkey #o_orderkey _ordHash (q21CandJoin, q21OrdsF)

      val allLinesOrd = V9Rel.orderBy #l_orderkey _ordHash linesRel
      val linesByOrder = V9Rel.partitionBy #l_orderkey _ordHash allLinesOrd
      val kOrdKey = mkKey "o_key" ["l_orderkey"] #l_orderkey
      val ordKeySpec = mkSpec ("ord_keys", V9Rel.EagerHash, [V9Rel.anyKey kOrdKey], [
        V9Rel.Col.int ("l_orderkey", #l_orderkey)
      ], [])
      val (multiSupKeys, multiLateSupKeys) =
        List.foldl (fn ((ok, partOrd), (msAcc, mlsAcc)) =>
          let
            val rows = V9Rel.orderedToList partOrd
            val nSup = V9Rel.Agg.run (V9Rel.Agg.countDistinct #l_suppkey _ordHash) rows
            val lateRows = List.filter (fn l => CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) rows
            val nLateSup = V9Rel.Agg.run (V9Rel.Agg.countDistinct #l_suppkey _ordHash) lateRows
            val msAcc' = if nSup >= 2 then {l_orderkey = ok} :: msAcc else msAcc
            val mlsAcc' = if nLateSup >= 2 then {l_orderkey = ok} :: mlsAcc else mlsAcc
          in
            (msAcc', mlsAcc')
          end) ([], []) linesByOrder
      val multiSupRel = V9Rel.fromList ordKeySpec multiSupKeys
      val multiLateSupRel = V9Rel.fromList ordKeySpec multiLateSupKeys
      val q21Filtered =
        V9Rel.antijoin #l_orderkey #l_orderkey _ordHash
          (V9Rel.semijoin #l_orderkey #l_orderkey _ordHash (q21CandRel, multiSupRel),
           multiLateSupRel)
      val kQ21Grp = mkKey "s_name" ["s_name"] #s_name
      val q21GrpSpec = mkSpec (UcContract.uc02Q21, V9Rel.EagerHash, [V9Rel.anyKey kQ21Grp], [
        V9Rel.Col.string ("s_name", #s_name),
        V9Rel.Col.int ("numwait", #numwait)
      ], [])
      val q21Grp = V9Rel.groupBy {
        by = #s_name,
        byAttrs = ["s_name"],
        aggAttrs = ["numwait"],
        dict = _ordHash,
        spec = q21GrpSpec,
        build = fn (sn, rs) => {s_name = sn, numwait = V9Rel.Agg.run V9Rel.Agg.count rs}
      } q21Filtered
      val q21Ord = V9Rel.head 100 (V9Rel.orderByCmp (fn (a, b) =>
        case Int.compare (#numwait b, #numwait a) of
          EQUAL => String.compare (#s_name a, #s_name b)
        | ord => ord) q21Grp)
      val q21Table = makeOrderedTable (UcContract.uc02Q21, fn r => [
        ParityHarness.CStr (#s_name r),
        ParityHarness.CInt (IntInf.fromInt (#numwait r))
      ], q21Ord)
    in
      [
        (UcContract.uc02Q1, q1Table),
        (UcContract.uc02Q3, q3Table),
        (UcContract.uc02Q5, q5Table),
        (UcContract.uc02Q9, q9Table),
        (UcContract.uc02Q21, q21Table)
      ]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  fun runUc3 () : (string * ParityHarness.table) list =
    let
      val kAccId = mkKey "accountId" ["accountId"] #accountId
      val kBranch = V9Rel.secondaryKey "branch" ["branch"] #branch _ordHash
      val accSpec = mkSpec ("uc3_accounts", V9Rel.LazyMemo,
        [V9Rel.anyKey kAccId, V9Rel.anyKey kBranch], [
          V9Rel.Col.int ("accountId", #accountId),
          V9Rel.Col.string ("branch", #branch),
          V9Rel.Col.int ("tier", #tier),
          V9Rel.Col.real ("balance", #balance),
          V9Rel.Col.string ("status", #status)
        ], [(["accountId"], ["branch", "tier", "balance", "status"])])

      val r0 = V9Rel.fromList accSpec UcData.uc3InitialAccounts

      fun applyOp (op1, rel) =
        case op1 of
          UcData.OInsert a => V9Rel.insert a rel
        | UcData.OUpsert a => V9Rel.upsert a rel
        | UcData.ODelete id => V9Rel.deleteByKey kAccId id rel

      val r1 = List.foldl applyOp r0 UcData.uc3Batch

      val {lo, hi} = UcData.uc3RangeBounds
      val ranged = V9Rel.rangeLookup kAccId (SOME lo) (SOME hi) r1
      val nycRanged = List.filter (fn r => #branch r = UcData.uc3SecondaryBranch) ranged
      val oltpOrd = V9Rel.orderBy #accountId _ordHash (V9Rel.fromList accSpec nycRanged)
      val oltpTable = makeOrderedTable (UcContract.uc03Oltp, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#accountId r)),
        ParityHarness.CStr (#branch r),
        ParityHarness.CInt (IntInf.fromInt (#tier r)),
        ParityHarness.CReal (#balance r),
        ParityHarness.CStr (#status r)
      ], oltpOrd)

      fun sumBalance rel =
        List.foldl (fn (r, s) => s + #balance r) 0.0 (V9Rel.toList rel)

      val probeHits =
        List.length (List.filter (fn k => not (List.null (V9Rel.lookup kAccId k r0))) UcData.uc3ProbeKeys)

      val conflictCaught =
        (ignore (V9Rel.insert UcData.uc3ConflictRow r0); false)
        handle V9Rel.KeyConflict _ => true

      val idempOk =
        V9Rel.size (V9Rel.insert UcData.uc3IdempotentRow r0) = V9Rel.size r0

      val _ = V9Rel.lookup kBranch UcData.uc3SecondaryBranch r1

      val kMetric = mkKey "metric" ["metric"] #metric
      val snapSpec = mkSpec (UcContract.uc03Snapshot, V9Rel.EagerHash, [V9Rel.anyKey kMetric], [
        V9Rel.Col.string ("metric", #metric),
        V9Rel.Col.int ("intVal", #intVal),
        V9Rel.Col.real ("realVal", #realVal)
      ], [])
      val snapRel = V9Rel.fromList snapSpec [
        {metric = "before_batch_count", intVal = V9Rel.size r0, realVal = sumBalance r0},
        {metric = "after_batch_count", intVal = V9Rel.size r1, realVal = sumBalance r1},
        {metric = "probe_found_count", intVal = probeHits, realVal = 0.0},
        {metric = "conflict_caught", intVal = if conflictCaught andalso idempOk then 1 else 0, realVal = 0.0}
      ]
    in
      [
        (UcContract.uc03Oltp, oltpTable),
        (UcContract.uc03Snapshot, V9Rel.toCanonical {workload = UcContract.uc03Snapshot} snapRel)
      ]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  fun runUc4 () : (string * ParityHarness.table) list =
    let
      val missing = #missingTokens Csv.defaultConfig
      fun isMissing s = List.exists (fn tok => tok = s) missing
      fun parseOptReal s =
        if isMissing s then NONE
        else
          case Real.fromString s of
            SOME x => if Real.isFinite x then SOME x else NONE
          | NONE => NONE
      fun parseOptStr s = if isMissing s then NONE else SOME s

      val kId = mkKey "id" ["id"] #id
      val rawSpec = mkSpec ("uc4_raw", V9Rel.EagerHash, [V9Rel.anyKey kId], [
        V9Rel.Col.int ("id", #id),
        V9Rel.Col.string ("region", #region),
        V9Rel.Col.string ("product", #product),
        V9Rel.Col.realOpt ("amount", #amount),
        V9Rel.Col.stringOpt ("note", #note)
      ], [])

      val rawRel = V9Rel.fromCsv {
        config = Csv.defaultConfig,
        spec = rawSpec,
        parseRow = fn (_, [sid, reg, prod, samt, snote]) => {
          id = valOf (Int.fromString sid),
          region = reg,
          product = prod,
          amount = parseOptReal samt,
          note = parseOptStr snote
        }
          | _ => raise Fail "UC4: unexpected CSV row width"
      } UcData.uc4DirtyCsv

      val notDropped = V9Rel.dropMissing (fn r => #note r <> SOME "Drop if null") rawRel

      val sortedById = V9Rel.toRel rawSpec (V9Rel.orderBy #id _ordHash notDropped)
      val dedupRel = V9Rel.dropDuplicates
        (fn r => (#region r, #product r, #amount r, #note r))
        _ordHash V9Rel.KeepFirst sortedById

      val noteFilled = V9Rel.fillMissing (fn r =>
        case #note r of
          SOME _ => r
        | NONE => {r where note = SOME "N/A"}) dedupRel

      val kProd = mkKey "product" ["product"] #product
      val gmSpec = mkSpec ("uc4_gmeans", V9Rel.EagerHash, [V9Rel.anyKey kProd], [
        V9Rel.Col.string ("product", #product),
        V9Rel.Col.real ("meanAmt", #meanAmt)
      ], [])
      val finiteRows = V9Rel.select (fn r => Option.isSome (#amount r)) noteFilled
      val gmeansRel = V9Rel.groupBy {
        by = #product,
        byAttrs = ["product"],
        aggAttrs = ["meanAmt"],
        dict = _ordHash,
        spec = gmSpec,
        build = fn (prod, rs) => {
          product = prod,
          meanAmt = V9Rel.Agg.run (V9Rel.Agg.mean (fn r => valOf (#amount r))) rs
        }
      } finiteRows

      fun getGroupMean prod =
        case V9Rel.lookup kProd prod gmeansRel of
          [g] => #meanAmt g
        | _ => 0.0

      val amtFilled = V9Rel.fillMissing (fn r =>
        case #amount r of
          SOME _ => r
        | NONE => {r where amount = SOME (getGroupMean (#product r))}) noteFilled

      val kEtlId = mkKey "id" ["id"] #id
      val etlSpec = mkSpec (UcContract.uc04Etl, V9Rel.EagerHash, [V9Rel.anyKey kEtlId], [
        V9Rel.Col.int ("id", #id),
        V9Rel.Col.string ("region", #region),
        V9Rel.Col.string ("product", #product),
        V9Rel.Col.real ("amount", #amount),
        V9Rel.Col.string ("note", #note)
      ], [])
      val etlRel = V9Rel.project {
        keep = ["id", "region", "product", "amount", "note"],
        spec = SOME etlSpec,
        proj = fn r => {
          id = #id r,
          region = #region r,
          product = #product r,
          amount = valOf (#amount r),
          note = valOf (#note r)
        }
      } amtFilled

      (* uc04_describe *)
      val rawFinite = Vector.fromList (List.mapPartial #amount (V9Rel.toList rawRel))
      val cleanAll = Vector.fromList (List.map #amount (V9Rel.toList etlRel))
      val sRaw = Stats.summarize rawFinite
      val sClean = Stats.summarize cleanAll
      val kDesc = mkKey "metric" ["metric"] #metric
      val descSpec = mkSpec (UcContract.uc04Describe, V9Rel.EagerHash, [V9Rel.anyKey kDesc], [
        V9Rel.Col.string ("metric", #metric),
        V9Rel.Col.int ("count", #count),
        V9Rel.Col.real ("mean", #mean),
        V9Rel.Col.real ("std", #std),
        V9Rel.Col.real ("min", #min),
        V9Rel.Col.real ("median", #median),
        V9Rel.Col.real ("max", #max)
      ], [])
      fun mkDescRow (name, s : Stats.summary) = {
        metric = name,
        count = #n s,
        mean = #mean s,
        std = #sd s,
        min = #min s,
        median = #median s,
        max = #max s
      }
      val descRel = V9Rel.fromList descSpec [
        mkDescRow ("amount_raw", sRaw),
        mkDescRow ("amount_clean", sClean)
      ]

      (* uc04_pivot *)
      val kRegProd = mkKey "rp" ["region", "product"] (fn r => (#region r, #product r))
      val pivSrcSpec = mkSpec ("uc4_piv_src", V9Rel.EagerHash, [V9Rel.anyKey kRegProd], [
        V9Rel.Col.string ("region", #region),
        V9Rel.Col.string ("product", #product),
        V9Rel.Col.real ("sales", #sales)
      ], [])
      val pivSrc = V9Rel.fromList pivSrcSpec UcData.uc4StaticPivotRows

      val kReg = mkKey "region" ["region"] #region
      val pivSpec = mkSpec (UcContract.uc04Pivot, V9Rel.EagerHash, [V9Rel.anyKey kReg], [
        V9Rel.Col.string ("region", #region),
        V9Rel.Col.real ("Laptop", #Laptop),
        V9Rel.Col.real ("Phone", #Phone),
        V9Rel.Col.real ("Tablet", #Tablet)
      ], [])
      val pivotRel = V9Rel.pivot {
        rowKey = #region,
        rowDict = _ordHash,
        colSelector = #product,
        colValues = (op=, ["Laptop", "Phone", "Tablet"]),
        agg = V9Rel.Agg.sumReal #sales,
        spec = pivSpec,
        build = fn (reg, [lap, ph, tab]) => {region = reg, Laptop = lap, Phone = ph, Tablet = tab}
                 | (reg, _) => {region = reg, Laptop = 0.0, Phone = 0.0, Tablet = 0.0}
      } pivSrc

      (* uc04_melt *)
      val kMelt = mkKey "rp" ["region", "product"] (fn r => (#region r, #product r))
      val meltSpec = mkSpec (UcContract.uc04Melt, V9Rel.EagerHash, [V9Rel.anyKey kMelt], [
        V9Rel.Col.string ("region", #region),
        V9Rel.Col.string ("product", #product),
        V9Rel.Col.real ("sales", #sales)
      ], [])
      val meltRel = V9Rel.melt {
        spec = meltSpec,
        cols = [("Laptop", #Laptop), ("Phone", #Phone), ("Tablet", #Tablet)],
        build = fn (r, prod, sales) => {region = #region r, product = prod, sales = sales}
      } pivotRel

      (* uc04_explode *)
      val kItem = mkKey "itemId" ["itemId"] #itemId
      val nestedSpec = mkSpec ("uc4_nested", V9Rel.EagerHash, [V9Rel.anyKey kItem], [
        V9Rel.Col.int ("itemId", #itemId),
        V9Rel.Col.string ("title", #title)
      ], [])
      val nestedRel = V9Rel.fromList nestedSpec UcData.uc4NestedTagRows
      val kExp = mkKey "item_tag" ["itemId", "tag"] (fn r => (#itemId r, #tag r))
      val expSpec = mkSpec (UcContract.uc04Explode, V9Rel.EagerHash, [V9Rel.anyKey kExp], [
        V9Rel.Col.int ("itemId", #itemId),
        V9Rel.Col.string ("tag", #tag)
      ], [])
      val explodeRel = V9Rel.explode {
        spec = expSpec,
        items = #tags,
        build = fn (r, tag) => {itemId = #itemId r, tag = tag}
      } nestedRel
    in
      [
        (UcContract.uc04Etl, V9Rel.toCanonical {workload = UcContract.uc04Etl} etlRel),
        (UcContract.uc04Describe, V9Rel.toCanonical {workload = UcContract.uc04Describe} descRel),
        (UcContract.uc04Pivot, V9Rel.toCanonical {workload = UcContract.uc04Pivot} pivotRel),
        (UcContract.uc04Melt, V9Rel.toCanonical {workload = UcContract.uc04Melt} meltRel),
        (UcContract.uc04Explode, V9Rel.toCanonical {workload = UcContract.uc04Explode} explodeRel)
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series (NYSE + PlotCalendar)      *)
  (* ================================================================ *)

  fun runUc5 () : (string * ParityHarness.table) list =
    let
      (* uc05_asof *)
      val kQ = mkKey "quoteId" ["quoteId"] #quoteId
      val qSpec = mkSpec ("uc5_quotes", V9Rel.EagerHash, [V9Rel.anyKey kQ], [
        V9Rel.Col.int ("quoteId", #quoteId),
        V9Rel.Col.string ("symbol", #symbol),
        V9Rel.Col.int ("tsMs", #tsMs),
        V9Rel.Col.real ("bidPx", #bidPx),
        V9Rel.Col.real ("askPx", #askPx)
      ], [])
      val kT = mkKey "tradeId" ["tradeId"] #tradeId
      val tSpec = mkSpec ("uc5_trades", V9Rel.EagerHash, [V9Rel.anyKey kT], [
        V9Rel.Col.int ("tradeId", #tradeId),
        V9Rel.Col.string ("symbol", #symbol),
        V9Rel.Col.int ("tsMs", #tsMs),
        V9Rel.Col.real ("tradePx", #tradePx),
        V9Rel.Col.int ("qty", #qty)
      ], [])
      val kAsof = mkKey "tradeId" ["tradeId"] #tradeId
      val asofSpec = mkSpec (UcContract.uc05Asof, V9Rel.EagerHash, [V9Rel.anyKey kAsof], [
        V9Rel.Col.int ("tradeId", #tradeId),
        V9Rel.Col.string ("symbol", #symbol),
        V9Rel.Col.int ("tsMs", #tsMs),
        V9Rel.Col.real ("tradePx", #tradePx),
        V9Rel.Col.realOpt ("bidPx", #bidPx)
      ], [])
      val quotesOrd = V9Rel.orderBy #tsMs _ordHash (V9Rel.fromList qSpec UcData.uc5Quotes)
      val tradesOrd = V9Rel.orderBy #tsMs _ordHash (V9Rel.fromList tSpec UcData.uc5Trades)
      val asofRaw = V9Rel.asofJoin {
        direction = V9Rel.Backward,
        byLeft = #symbol,
        byRight = #symbol,
        groupDict = _ordHash,
        timeLeft = Real.fromInt o #tsMs,
        timeRight = Real.fromInt o #tsMs,
        tolerance = SOME (Real.fromInt UcData.uc5AsofToleranceMs),
        spec = asofSpec,
        merge = fn (tr, qOpt) => {
          tradeId = #tradeId tr,
          symbol = #symbol tr,
          tsMs = #tsMs tr,
          tradePx = #tradePx tr,
          bidPx = Option.map #bidPx qOpt
        }
      } (tradesOrd, quotesOrd)
      val asofOrd = V9Rel.orderBy (fn r => (#symbol r, #tradeId r)) _ordHash (V9Rel.toRel asofSpec asofRaw)
      val asofTable = makeOrderedTable (UcContract.uc05Asof, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#tradeId r)),
        ParityHarness.CStr (#symbol r),
        ParityHarness.CInt (IntInf.fromInt (#tsMs r)),
        ParityHarness.CReal (#tradePx r),
        case #bidPx r of NONE => ParityHarness.CNull | SOME px => ParityHarness.CReal px
      ], asofOrd)

      (* uc05_ohlcv *)
      val kBar = mkKey "sds" ["symbol", "date", "seq"] (fn r => (#symbol r, #date r, #seq r))
      val barSpec = mkSpec ("uc5_bars", V9Rel.EagerHash, [V9Rel.anyKey kBar], [
        V9Rel.Col.string ("symbol", #symbol),
        dateCol ("date", #date),
        V9Rel.Col.int ("seq", #seq),
        V9Rel.Col.real ("price", #price),
        V9Rel.Col.real ("volume", #volume)
      ], [])
      val barsRel = V9Rel.fromList barSpec UcData.uc5IntradayBars
      val kOhlc = mkKey "sd" ["symbol", "date"] (fn r => (#symbol r, #date r))
      val ohlcSpec = mkSpec (UcContract.uc05Ohlcv, V9Rel.EagerHash, [V9Rel.anyKey kOhlc], [
        V9Rel.Col.string ("symbol", #symbol),
        dateCol ("date", #date),
        V9Rel.Col.real ("open", #openPx),
        V9Rel.Col.real ("high", #high),
        V9Rel.Col.real ("low", #low),
        V9Rel.Col.real ("close", #close),
        V9Rel.Col.real ("volume", #volume)
      ], [])
      val ohlcRel = V9Rel.groupBy {
        by = fn r => (#symbol r, #date r),
        byAttrs = ["symbol", "date"],
        aggAttrs = ["open", "high", "low", "close", "volume"],
        dict = _ordHash,
        spec = ohlcSpec,
        build = fn ((sym, dt), rs) =>
          let
            val sorted = ListSort.sort (fn (a, b) => Int.compare (#seq a, #seq b)) rs
            val first = List.hd sorted
            val last = List.last sorted
          in
            {
              symbol = sym,
              date = dt,
              openPx = #price first,
              high = V9Rel.Agg.run (V9Rel.Agg.maxReal #price) sorted,
              low = V9Rel.Agg.run (V9Rel.Agg.minReal #price) sorted,
              close = #price last,
              volume = V9Rel.Agg.run (V9Rel.Agg.sumReal #volume) sorted
            }
          end
      } barsRel
      val ohlcOrd = V9Rel.orderBy (fn r => (#symbol r, #date r)) _ordHash ohlcRel
      val ohlcTable = makeOrderedTable (UcContract.uc05Ohlcv, fn r => [
        ParityHarness.CStr (#symbol r),
        ParityHarness.CDate (CivilDate.toRataDie (#date r)),
        ParityHarness.CReal (#openPx r),
        ParityHarness.CReal (#high r),
        ParityHarness.CReal (#low r),
        ParityHarness.CReal (#close r),
        ParityHarness.CReal (#volume r)
      ], ohlcOrd)

      (* uc05_window *)
      val parts = V9Rel.partitionBy #symbol _ordHash ohlcOrd
      val kWin = mkKey "sd" ["symbol", "date"] (fn r => (#symbol r, #date r))
      val winSpec = mkSpec (UcContract.uc05Window, V9Rel.EagerHash, [V9Rel.anyKey kWin], [
        V9Rel.Col.string ("symbol", #symbol),
        dateCol ("date", #date),
        V9Rel.Col.real ("close", #close),
        V9Rel.Col.real ("prevClose", #prevClose),
        V9Rel.Col.real ("ret", #ret),
        V9Rel.Col.real ("sma20", #sma20),
        V9Rel.Col.real ("vol20", #vol20),
        V9Rel.Col.real ("drawdown", #drawdown),
        V9Rel.Col.int ("rank", #rank)
      ], [])

      val aaplChartRef : {dates : CivilDate.t list, closes : real list, sma20 : real list, vol20 : real list} option ref = ref NONE

      fun computePartition (sym, pOrd) =
        let
          val rows = V9Rel.orderedToList pOrd
          val prevs = V9Rel.lag 1 #close pOrd
          val sma20s = V9Rel.rollingMean {window = 20, minPeriods = 1, get = #close} pOrd
          val vol20s = V9Rel.rollingStd {window = 20, minPeriods = 2, get = #close} pOrd
          val cummaxs = V9Rel.cummax #close pOrd

          val descOrd = V9Rel.orderByDesc #close _ordHash (V9Rel.toRel ohlcSpec pOrd)
          val descRows = V9Rel.orderedToList descOrd
          val descRanks = V9Rel.rank #close _ordHash descOrd
          val dateRankPairs = ListPair.zip (List.map #date descRows, descRanks)
          fun rankOf d =
            case List.find (fn (d', _) => CivilDate.compare (d, d') = EQUAL) dateRankPairs of
              SOME (_, rnk) => rnk
            | NONE => 0

          fun buildRows (idx, [], _, _, _, _, acc) = List.rev acc
            | buildRows (idx, r :: rs, pc :: pcs, sm :: sms, vl :: vls, cm :: cms, acc) =
                if idx < 19 then
                  buildRows (idx + 1, rs, pcs, sms, vls, cms, acc)
                else
                  let
                    val pClose = case pc of SOME x => x | NONE => #close r
                    val ret = (#close r - pClose) / pClose
                    val dd = (#close r - cm) / cm
                    val item = {
                      symbol = #symbol r,
                      date = #date r,
                      close = #close r,
                      prevClose = pClose,
                      ret = ret,
                      sma20 = valOf sm,
                      vol20 = case vl of SOME x => x | NONE => 0.0,
                      drawdown = dd,
                      rank = rankOf (#date r)
                    }
                  in
                    buildRows (idx + 1, rs, pcs, sms, vls, cms, item :: acc)
                  end
            | buildRows (_, _, _, _, _, _, acc) = List.rev acc

          val outRows = buildRows (0, rows, prevs, sma20s, vol20s, cummaxs, [])
          val () =
            if sym = "AAPL" then
              aaplChartRef := SOME {
                dates = List.map #date rows,
                closes = List.map #close rows,
                sma20 = List.map (fn x => case x of SOME v => v | NONE => 0.0)
                          (List.drop (sma20s, Int.min (19, List.length sma20s))),
                vol20 = List.map (fn x => case x of SOME v => v | NONE => 0.0)
                          (List.drop (vol20s, Int.min (19, List.length vol20s)))
              }
            else ()
        in
          outRows
        end

      val allWinRows = List.concat (List.map computePartition parts)
      val winOrd = V9Rel.orderBy (fn r => (#symbol r, #date r)) _ordHash (V9Rel.fromList winSpec allWinRows)
      val winTable = makeOrderedTable (UcContract.uc05Window, fn r => [
        ParityHarness.CStr (#symbol r),
        ParityHarness.CDate (CivilDate.toRataDie (#date r)),
        ParityHarness.CReal (#close r),
        ParityHarness.CReal (#prevClose r),
        ParityHarness.CReal (#ret r),
        ParityHarness.CReal (#sma20 r),
        ParityHarness.CReal (#vol20 r),
        ParityHarness.CReal (#drawdown r),
        ParityHarness.CInt (IntInf.fromInt (#rank r))
      ], winOrd)

      val () =
        case !aaplChartRef of
          SOME chartData =>
            ignore (UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v9.svg" chartData)
        | NONE => ()
    in
      [
        (UcContract.uc05Asof, asofTable),
        (UcContract.uc05Ohlcv, ohlcTable),
        (UcContract.uc05Window, winTable)
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog via V9Wcoj        *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val kEdge = mkKey "edge" ["src", "dst"] (fn e => (#src e, #dst e))
      val edgeSpec = mkSpec ("uc6_edges", V9Rel.EagerHash, [V9Rel.anyKey kEdge], [
        V9Rel.Col.int ("src", #src),
        V9Rel.Col.int ("dst", #dst)
      ], [])
      val edgesRel = V9Rel.fromList edgeSpec UcData.uc6GraphEdges
      val fwdRel = V9Rel.select (fn e => #src e < #dst e) edgesRel
      val bwdRel = V9Rel.select (fn e => #src e > #dst e) edgesRel

      val eTrie = V9Wcoj.fromRel2 (fn e => (#src e, #dst e)) _ordHash ("src", "dst") edgesRel
      val fwdTrie = V9Wcoj.fromRel2 (fn e => (#src e, #dst e)) _ordHash ("src", "dst") fwdRel
      val bwdTrie = V9Wcoj.fromRel2 (fn e => (#src e, #dst e)) _ordHash ("src", "dst") bwdRel

      (* uc06_triangles via V9Wcoj.wcoj *)
      val kTri = mkKey "tri" ["x", "y", "z"] (fn r => (#x r, #y r, #z r))
      val triSpec = mkSpec (UcContract.uc06Triangles, V9Rel.EagerHash, [V9Rel.anyKey kTri], [
        V9Rel.Col.int ("x", #x),
        V9Rel.Col.int ("y", #y),
        V9Rel.Col.int ("z", #z)
      ], [])
      val triTrie = V9Wcoj.wcoj {
        vars = ["x", "y", "z"],
        atoms = [
          V9Wcoj.atom (fwdTrie, ["x", "y"]),
          V9Wcoj.atom (fwdTrie, ["y", "z"]),
          V9Wcoj.atom (bwdTrie, ["z", "x"])
        ]
      }
      val triRel = V9Wcoj.toRel (fn v => {
        x = Vector.sub (v, 0),
        y = Vector.sub (v, 1),
        z = Vector.sub (v, 2)
      }) triSpec triTrie

      (* uc06_4cliques via V9Wcoj.cliques4 *)
      val kQ4 = mkKey "q4" ["a", "b", "c", "d"] (fn r => (#a r, #b r, #c r, #d r))
      val q4Spec = mkSpec (UcContract.uc06Cliques4, V9Rel.EagerHash, [V9Rel.anyKey kQ4], [
        V9Rel.Col.int ("a", #a),
        V9Rel.Col.int ("b", #b),
        V9Rel.Col.int ("c", #c),
        V9Rel.Col.int ("d", #d)
      ], [])
      val cliq4Rel = V9Wcoj.cliques4 {
        src = #src,
        dst = #dst,
        dict = _ordHash,
        spec = q4Spec,
        build = fn (a, b, c, d) => {a = a, b = b, c = c, d = d}
      } fwdRel

      (* uc06_diamonds via V9Wcoj.wcoj *)
      val kDiam = mkKey "diam" ["a", "b", "c", "d"] (fn r => (#a r, #b r, #c r, #d r))
      val diamSpec = mkSpec (UcContract.uc06Diamonds, V9Rel.EagerHash, [V9Rel.anyKey kDiam], [
        V9Rel.Col.int ("a", #a),
        V9Rel.Col.int ("b", #b),
        V9Rel.Col.int ("c", #c),
        V9Rel.Col.int ("d", #d)
      ], [])
      val rawDiam = V9Wcoj.wcoj {
        vars = ["a", "b", "c", "d"],
        atoms = [
          V9Wcoj.atom (eTrie, ["a", "b"]),
          V9Wcoj.atom (eTrie, ["a", "c"]),
          V9Wcoj.atom (eTrie, ["b", "d"]),
          V9Wcoj.atom (eTrie, ["c", "d"])
        ]
      }
      val diamRows = List.mapPartial (fn v =>
        let
          val a = Vector.sub (v, 0)
          val b = Vector.sub (v, 1)
          val c = Vector.sub (v, 2)
          val d = Vector.sub (v, 3)
        in
          if b < c andalso a <> d andalso a <> b andalso a <> c andalso b <> d andalso c <> d then
            SOME {a = a, b = b, c = c, d = d}
          else NONE
        end) (V9Wcoj.toVectors rawDiam)
      val diamRel = V9Rel.fromList diamSpec diamRows

      (* uc06_reach via V9Wcoj.reach *)
      val kReach = mkKey "reach" ["src", "dst"] (fn r => (#src r, #dst r))
      val reachSpec = mkSpec (UcContract.uc06Reach, V9Rel.EagerHash, [V9Rel.anyKey kReach], [
        V9Rel.Col.int ("src", #src),
        V9Rel.Col.int ("dst", #dst)
      ], [])
      val reachPairs = V9Wcoj.reach _ordHash
        (List.map (fn e => (#parent e, #child e)) UcData.uc6BomEdges)
      val reachRel = V9Rel.fromList reachSpec
        (List.map (fn (s, d) => {src = s, dst = d}) reachPairs)
    in
      [
        (UcContract.uc06Triangles, V9Rel.toCanonical {workload = UcContract.uc06Triangles} triRel),
        (UcContract.uc06Cliques4, V9Rel.toCanonical {workload = UcContract.uc06Cliques4} cliq4Rel),
        (UcContract.uc06Diamonds, V9Rel.toCanonical {workload = UcContract.uc06Diamonds} diamRel),
        (UcContract.uc06Reach, V9Rel.toCanonical {workload = UcContract.uc06Reach} reachRel)
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance (DBSP Z-Sets V9Ivm)  *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      val custsZ = V9Ivm.filter #active (V9Ivm.fromList _ordHash UcData.uc7Customers)
      val emptyCusts : UcData.uc7_customer V9Ivm.zset = V9Ivm.empty _ordHash
      val ordsZ0 = V9Ivm.filter (fn o1 => #priority o1 <= 2) (V9Ivm.fromList _ordHash UcData.uc7Orders)

      val (jSt0, jOut0) = V9Ivm.initJoin {
        leftKey = #custId,
        rightKey = #custId,
        keyDict = _ordHash,
        combine = fn (o1, c) => {orderId = #orderId o1, segment = #segment c, amount = #amount o1},
        outDict = _ordHash
      } (ordsZ0, custsZ)

      val (gSt0, gOut0) = V9Ivm.initGroupCountSumReal {
        key = #segment,
        keyDict = _ordHash,
        value = #amount,
        combine = fn (seg, cnt, tot) => {segment = seg, orderCount = cnt, totalAmount = tot},
        outDict = _ordHash
      } jOut0

      fun summarizeView (z : {segment : string, orderCount : int, totalAmount : real} V9Ivm.zset) : int * real =
        V9Ivm.foldl (fn (r, w, (cAcc, sAcc)) =>
          (cAcc + w * #orderCount r, sAcc + Real.fromInt w * #totalAmount r)) (0, 0.0) z

      val (c0, s0) = summarizeView gOut0

      val (_, _, finalView, histRev) =
        List.foldl (fn (b : UcData.uc7_batch, (jSt, gSt, curView, hAcc)) =>
          let
            val deltas = List.mapPartial (fn d =>
              if #priority (#order d) <= 2 then SOME (#order d, #sign d) else NONE) (#orderDeltas b)
            val dOrd = V9Ivm.fromWeightedList _ordHash deltas
            val (jSt', dJ) = V9Ivm.stepJoin (jSt, dOrd, emptyCusts)
            val (gSt', dG) = V9Ivm.groupCountSumRealDelta (gSt, dJ)
            val curView' = V9Ivm.add (curView, dG)
            val (cnt, tot) = summarizeView curView'
            val hRow = {batchId = #batchId b, rowCount = cnt, totalSum = tot}
          in
            (jSt', gSt', curView', hRow :: hAcc)
          end) (jSt0, gSt0, gOut0, [{batchId = 0, rowCount = c0, totalSum = s0}]) UcData.uc7Batches

      val kSeg = mkKey "segment" ["segment"] #segment
      val ivmSpec = mkSpec (UcContract.uc07Ivm, V9Rel.EagerHash, [V9Rel.anyKey kSeg], [
        V9Rel.Col.string ("segment", #segment),
        V9Rel.Col.int ("orderCount", #orderCount),
        V9Rel.Col.real ("totalAmount", #totalAmount)
      ], [])
      val finalRel = V9Ivm.toRel ivmSpec finalView

      val kHist = mkKey "batchId" ["batchId"] #batchId
      val histSpec = mkSpec (UcContract.uc07History, V9Rel.EagerHash, [V9Rel.anyKey kHist], [
        V9Rel.Col.int ("batchId", #batchId),
        V9Rel.Col.int ("rowCount", #rowCount),
        V9Rel.Col.real ("totalSum", #totalSum)
      ], [])
      val histOrd = V9Rel.orderBy #batchId _ordHash (V9Rel.fromList histSpec (List.rev histRev))
      val histTable = makeOrderedTable (UcContract.uc07History, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#batchId r)),
        ParityHarness.CInt (IntInf.fromInt (#rowCount r)),
        ParityHarness.CReal (#totalSum r)
      ], histOrd)
    in
      [
        (UcContract.uc07Ivm, V9Rel.toCanonical {workload = UcContract.uc07Ivm} finalRel),
        (UcContract.uc07History, histTable)
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  fun runUc8 () : (string * ParityHarness.table) list =
    let
      fun ratingCol (name, get) =
        V9Rel.Col.custom {
          name = name,
          ty = "string",
          toCell = fn r => ParityHarness.CStr (UcData.creditRatingToString (get r)),
          toText = fn r => SOME (UcData.creditRatingToString (get r)),
          toReal = NONE,
          toSql = fn r => SqliteValue.Text (UcData.creditRatingToString (get r))
        }
      fun ratCol (name, get) =
        V9Rel.Col.custom {
          name = name,
          ty = "string",
          toCell = fn r => ParityHarness.CStr (Rational.toString (get r)),
          toText = fn r => SOME (Rational.toString (get r)),
          toReal = SOME (fn r => SOME (Rational.toReal (get r))),
          toSql = fn r => SqliteValue.Text (Rational.toString (get r))
        }
      fun ballCol (name, get) =
        V9Rel.Col.custom {
          name = name,
          ty = "real",
          toCell = fn r => ParityHarness.CReal (RealBall.toReal (get r)),
          toText = fn r => SOME (UcData.showRealBall (get r)),
          toReal = SOME (fn r => SOME (RealBall.toReal (get r))),
          toSql = fn r => SqliteValue.Real (RealBall.toReal (get r))
        }
      fun termCol (name, get) =
        V9Rel.Col.custom {
          name = name,
          ty = "string",
          toCell = fn r => ParityHarness.CStr (UcData.showTerm (get r)),
          toText = fn r => SOME (UcData.showTerm (get r)),
          toReal = NONE,
          toSql = fn r => SqliteValue.Text (UcData.showTerm (get r))
        }

      val kInst = mkKey "instId" ["instId"] #instId
      val instSpec = mkSpec ("uc8_inst", V9Rel.EagerHash, [V9Rel.anyKey kInst], [
        V9Rel.Col.int ("instId", #instId),
        ratingCol ("rating", #rating),
        ratCol ("weight", #weight),
        ballCol ("spreadBall", #spreadBall),
        dateCol ("maturity", #maturity),
        termCol ("ruleTerm", #ruleTerm)
      ], [])
      val instRel = V9Rel.fromList instSpec UcData.uc8Instruments

      val kRat = mkKey "rating" ["rating"] #rating
      val metaSpec = mkSpec ("uc8_meta", V9Rel.EagerHash, [V9Rel.anyKey kRat], [
        ratingCol ("rating", #rating),
        ratCol ("maxRiskWeight", #maxRiskWeight),
        V9Rel.Col.bool ("investmentGrade", #investmentGrade)
      ], [])
      val metaRel = V9Rel.fromList metaSpec UcData.uc8RatingMeta

      val thresh = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)
      val filtInst = V9Rel.select (fn r => Rational.> (#weight r, thresh)) instRel

      val kDom = mkKey "instId" ["instId"] #instId
      val domSpec = mkSpec (UcContract.uc08Domains, V9Rel.EagerHash, [V9Rel.anyKey kDom], [
        V9Rel.Col.int ("instId", #instId),
        ratingCol ("rating", #rating),
        ratCol ("weight", #weight),
        ballCol ("spreadBall", #spreadBall),
        dateCol ("maturity", #maturity),
        termCol ("termStr", #ruleTerm),
        V9Rel.Col.bool ("investmentGrade", #investmentGrade)
      ], [])

      val joined = V9Rel.equijoinOn {
        leftKey = #rating,
        rightKey = #rating,
        dict = _ordHash,
        eqPairs = [("rating", "rating")],
        spec = domSpec,
        merge = fn (i, m) => i ++ (m \ {rating})
      } (filtInst, metaRel)

      val ord = V9Rel.orderBy #instId _ordHash joined
      val table = makeOrderedTable (UcContract.uc08Domains, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#instId r)),
        ParityHarness.CStr (UcData.creditRatingToString (#rating r)),
        ParityHarness.CStr (Rational.toString (#weight r)),
        ParityHarness.CReal (RealBall.toReal (#spreadBall r)),
        ParityHarness.CDate (CivilDate.toRataDie (#maturity r)),
        ParityHarness.CStr (UcData.showTerm (#ruleTerm r)),
        ParityHarness.CBool (#investmentGrade r)
      ], ord)
    in
      [(UcContract.uc08Domains, table)]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  fun runUc10 () : (string * ParityHarness.table) list =
    let
      val kRow = mkKey "ck" ["zip", "dept", "empId", "course", "room"]
                   (fn r => (#zip r, #dept r, #empId r, #course r, #room r))
      val fdsList =
        List.map (fn {lhs, rhs} => (FdSet.setToList lhs, FdSet.setToList rhs))
                 (FdSet.toList UcData.uc10TargetFds)
      val rowSpec = mkSpec ("uc10_rows", V9Rel.EagerHash, [V9Rel.anyKey kRow], [
        V9Rel.Col.string ("zip", #zip),
        V9Rel.Col.string ("city", #city),
        V9Rel.Col.string ("state", #state),
        V9Rel.Col.string ("dept", #dept),
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.real ("salary", #salary),
        V9Rel.Col.string ("course", #course),
        V9Rel.Col.string ("room", #room),
        V9Rel.Col.string ("slot", #slot)
      ], fdsList)
      val validRel = V9Rel.fromList rowSpec UcData.uc10ValidRows

      val c1 = FdSet.setEqual (
        FdSet.closure (UcData.uc10TargetFds, FdSet.setFromList ["zip"]),
        FdSet.setFromList ["zip", "city", "state"])

      val keepAttrs = ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"]
      val keepSet = FdSet.setFromList keepAttrs
      val projFds = FdSet.propagateProject {
        universe = FdSet.setFromList UcData.uc10Attrs,
        keep = keepSet,
        fds = UcData.uc10TargetFds
      }
      val synthCks = FdSet.candidateKeys {universe = keepSet, fds = projFds, maxKeys = 16}
      val expCk = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val c2 = List.exists (fn ck => FdSet.setEqual (ck, expCk)) synthCks

      val c3 = not (FdSet.isBcnf {
        universe = FdSet.setFromList UcData.uc10Attrs,
        fds = UcData.uc10TargetFds
      })

      val zipFds = FdSet.fromList [{lhs = FdSet.setFromList ["zip"], rhs = FdSet.setFromList ["city", "state"]}]
      val c4 = FdSet.isBcnf {
        universe = FdSet.setFromList ["zip", "city", "state"],
        fds = zipFds
      }

      val c5 = not (Option.isSome (V9Rel.verifyFds UcData.uc10GetAttr validRel))
      val c6 = Option.isSome (FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows)

      val kCheck = mkKey "checkName" ["checkName"] #checkName
      val fdSpec = mkSpec (UcContract.uc10Fd, V9Rel.EagerHash, [V9Rel.anyKey kCheck], [
        V9Rel.Col.string ("checkName", #checkName),
        V9Rel.Col.bool ("passed", #passed),
        V9Rel.Col.string ("detail", #detail)
      ], [])
      val fdRel = V9Rel.fromList fdSpec [
        {checkName = "closure_zip", passed = c1, detail = "zip+={zip,city,state}"},
        {checkName = "project_key_synth", passed = c2, detail = "key={zip,dept,empId,course,room}"},
        {checkName = "bcnf_full_false", passed = c3, detail = "full_is_bcnf=false"},
        {checkName = "bcnf_zip_true", passed = c4, detail = "zip_is_bcnf=true"},
        {checkName = "verify_valid_none", passed = c5, detail = "valid_violations=0"},
        {checkName = "verify_violating_some", passed = c6, detail = "violating_detected=true"}
      ]

      (* uc10_bcnf: project uc10ValidRows onto (zip, city, state, dept, empId, salary) *)
      val kBcnf = mkKey "bcnf_key" ["zip", "dept", "empId"] (fn r => (#zip r, #dept r, #empId r))
      val bcnfSpec = mkSpec (UcContract.uc10Bcnf, V9Rel.EagerHash, [V9Rel.anyKey kBcnf], [
        V9Rel.Col.string ("zip", #zip),
        V9Rel.Col.string ("city", #city),
        V9Rel.Col.string ("state", #state),
        V9Rel.Col.string ("dept", #dept),
        V9Rel.Col.int ("empId", #empId),
        V9Rel.Col.real ("salary", #salary)
      ], [])
      val bcnfRel = V9Rel.project {
        keep = ["zip", "city", "state", "dept", "empId", "salary"],
        spec = SOME bcnfSpec,
        proj = fn r => r \ {course, room, slot}
      } validRel
    in
      [
        (UcContract.uc10Fd, V9Rel.toCanonical {workload = UcContract.uc10Fd} fdRel),
        (UcContract.uc10Bcnf, V9Rel.toCanonical {workload = UcContract.uc10Bcnf} bcnfRel)
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & V9Plan SQLite Pushdown        *)
  (* ================================================================ *)

  fun runUc12 () : (string * ParityHarness.table) list * UcContract.pushdown_telemetry list =
    let
      (* ---- uc12a_roundtrip ---- *)
      val ds20k = UcData.uc12aDataset 20000

      val k12aRow = mkKey "id" ["id"] #id
      val row12aSpec = mkSpec ("uc12a_rows", V9Rel.EagerHash, [V9Rel.anyKey k12aRow], [
        V9Rel.Col.int ("id", #id),
        V9Rel.Col.int ("bucket", #bucket),
        V9Rel.Col.string ("code", #code),
        V9Rel.Col.real ("valReal", #valReal)
      ], [])

      val kBucket = mkKey "bucket" ["bucket"] #bucket
      val grp12aSpec = mkSpec (UcContract.uc12aRoundtrip, V9Rel.EagerHash, [V9Rel.anyKey kBucket], [
        V9Rel.Col.int ("bucket", #bucket),
        V9Rel.Col.int ("rowCount", #rowCount),
        V9Rel.Col.real ("totalVal", #totalVal)
      ], [])

      val uc12aRel = Sqlite.withMemory (fn db =>
        let
          val srcRel = V9Rel.fromList row12aSpec ds20k
          val () = V9Rel.toSqliteAuto db {table = "uc12a", dropIfExists = true} srcRel
          val p12a =
            V9Plan.pipe (
              V9Plan.fromSqliteTable {db = db, table = "uc12a", tracker = NONE},
              V9Plan.filter (V9Expr.E.eq (V9Expr.E.modulo (V9Expr.E.col "id", V9Expr.E.int 2), V9Expr.E.int 0)))
            |> (fn p => V9Plan.groupBy ["bucket"] [
                  V9Expr.A.count "rowCount",
                  V9Expr.A.sum ("totalVal", V9Expr.E.col "valReal")
                ] p)
        in
          V9Plan.toRel {
            spec = grp12aSpec,
            decode = fn rv => {
              bucket = V9Plan.rowInt (rv, "bucket"),
              rowCount = V9Plan.rowInt (rv, "rowCount"),
              totalVal = V9Plan.rowReal (rv, "totalVal")
            }
          } p12a
        end)

      (* ---- uc12b_pushdown & uc12b_hybrid via V9Plan ---- *)
      val db12bPath = "/tmp/rune_uc12b_v9.sqlite"
      val info12b = UcData.buildUc12bDb db12bPath
      val totalDbRows = #nFacts info12b + #nDims info12b

      val kReg = mkKey "region" ["region"] #region
      val out12bSpec = mkSpec ("uc12b_out", V9Rel.EagerHash, [V9Rel.anyKey kReg], [
        V9Rel.Col.string ("region", #region),
        V9Rel.Col.int ("n_facts", #n_facts),
        V9Rel.Col.real ("total_amt", #total_amt)
      ], [])

      val pushCnt = SqliteBridge.newCounter ()
      val hybCnt = SqliteBridge.newCounter ()

      val (pushOrd, hybOrd, pushExplain, hybExplain) =
        Sqlite.withDb db12bPath (fn db =>
          let
            val factsSch = [
              ("fact_id", V9Expr.TInt), ("dim_id", V9Expr.TInt),
              ("amount", V9Expr.TReal), ("qty", V9Expr.TInt), ("tag", V9Expr.TStr)
            ]
            val dimsSch = [
              ("dim_id", V9Expr.TInt), ("region", V9Expr.TStr),
              ("dim_cat", V9Expr.TStr), ("weight", V9Expr.TReal)
            ]

            val pushPlan =
              V9Plan.pipe (
                V9Plan.scanSqlite {db = db, table = "facts", schema = factsSch, tracker = SOME pushCnt},
                V9Plan.join {
                  right = V9Plan.scanSqlite {db = db, table = "dims", schema = dimsSch, tracker = SOME pushCnt},
                  leftOn = ["dim_id"], rightOn = ["dim_id"], how = V9Plan.Inner, suffix = "_r"
                })
              |> V9Plan.filter (V9Expr.E.andE (
                   V9Expr.E.eq (V9Expr.E.col "dim_cat", V9Expr.E.str "Hardware"),
                   V9Expr.E.gt (V9Expr.E.col "amount", V9Expr.E.real 50.0)))
              |> V9Plan.groupBy ["region"] [
                   V9Expr.A.count "n_facts",
                   V9Expr.A.sum ("total_amt", V9Expr.E.mul (V9Expr.E.col "amount", V9Expr.E.col "weight"))
                 ]
              |> V9Plan.sort [("total_amt", V9Plan.Desc), ("region", V9Plan.Asc)]
              |> V9Plan.limit 10

            val tagOrMod3 =
              V9Expr.E.udf {
                name = "tag_or_round_mod3",
                retTy = V9Expr.TBool,
                fnVal = fn [V9Expr.SStr t, V9Expr.SReal amt] =>
                             V9Expr.SBool (t = "A" orelse Real.round amt mod 3 = 0)
                         | _ => V9Expr.SBool false
              } [V9Expr.E.col "tag", V9Expr.E.col "amount"]

            val hybPlan =
              V9Plan.pipe (
                V9Plan.scanSqlite {db = db, table = "facts", schema = factsSch, tracker = SOME hybCnt},
                V9Plan.join {
                  right = V9Plan.scanSqlite {db = db, table = "dims", schema = dimsSch, tracker = SOME hybCnt},
                  leftOn = ["dim_id"], rightOn = ["dim_id"], how = V9Plan.Inner, suffix = "_r"
                })
              |> V9Plan.filter (V9Expr.E.andE (
                   V9Expr.E.andE (
                     V9Expr.E.eq (V9Expr.E.col "dim_cat", V9Expr.E.str "Hardware"),
                     V9Expr.E.gt (V9Expr.E.col "amount", V9Expr.E.real 50.0)),
                   tagOrMod3))
              |> V9Plan.groupBy ["region"] [
                   V9Expr.A.count "n_facts",
                   V9Expr.A.sum ("total_amt", V9Expr.E.mul (V9Expr.E.col "amount", V9Expr.E.col "weight"))
                 ]
              |> V9Plan.sort [("total_amt", V9Plan.Desc), ("region", V9Plan.Asc)]
              |> V9Plan.limit 10

            fun decodeOut rv = {
              region = V9Plan.rowStr (rv, "region"),
              n_facts = V9Plan.rowInt (rv, "n_facts"),
              total_amt = V9Plan.rowReal (rv, "total_amt")
            }

            val pOrd = V9Plan.toOrdered {spec = out12bSpec, decode = decodeOut} pushPlan
            val hOrd = V9Plan.toOrdered {spec = out12bSpec, decode = decodeOut} hybPlan
            val pExp = Pretty.render 240 (V9Plan.toDoc (V9Plan.optimize pushPlan))
            val hExp = Pretty.render 240 (V9Plan.toDoc (V9Plan.optimize hybPlan))
          in
            (pOrd, hOrd, pExp, hExp)
          end)
        handle e => ((OS.FileSys.remove db12bPath handle OS.SysErr _ => ()); raise e)

      val () = (OS.FileSys.remove db12bPath handle OS.SysErr _ => ())
      val pushFetched = SqliteBridge.fetchedRows pushCnt
      val hybFetched = SqliteBridge.fetchedRows hybCnt

      val pushTbl = makeOrderedTable (UcContract.uc12bPushdown, fn r => [
        ParityHarness.CStr (#region r),
        ParityHarness.CInt (IntInf.fromInt (#n_facts r)),
        ParityHarness.CReal (#total_amt r)
      ], pushOrd)

      val hybTbl = makeOrderedTable (UcContract.uc12bHybrid, fn r => [
        ParityHarness.CStr (#region r),
        ParityHarness.CInt (IntInf.fromInt (#n_facts r)),
        ParityHarness.CReal (#total_amt r)
      ], hybOrd)

      val telems : UcContract.pushdown_telemetry list = [
        {
          variant = variantName,
          workload = UcContract.uc12bPushdown,
          totalDbRows = totalDbRows,
          fetchedRows = pushFetched,
          pushedDown = pushFetched <= 10,
          notes = "V9Plan full SQL pushdown (WHERE/JOIN/GROUP BY/ORDER BY/LIMIT): " ^ pushExplain
        },
        {
          variant = variantName,
          workload = UcContract.uc12bHybrid,
          totalDbRows = totalDbRows,
          fetchedRows = hybFetched,
          pushedDown = hybFetched < totalDbRows,
          notes = "V9Plan partial SQL pushdown (JOIN + WHERE pushed to SQLite, local SML UDF residual): " ^ hybExplain
        }
      ]
    in
      (
        [
          (UcContract.uc12aRoundtrip, V9Rel.toCanonical {workload = UcContract.uc12aRoundtrip} uc12aRel),
          (UcContract.uc12bPushdown, pushTbl),
          (UcContract.uc12bHybrid, hybTbl)
        ],
        telems
      )
    end

  (* ================================================================ *)
  (* Entry Points                                                     *)
  (* ================================================================ *)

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
      val allTables = uc1 @ uc2 @ uc3 @ uc4 @ uc5 @ uc6 @ uc7 @ uc8 @ uc10 @ uc12
    in
      {
        result = {variant = variantName, tables = allTables},
        skipped = [],
        pushdowns = telems
      }
    end

  fun run () : ParityHarness.table list =
    List.map #2 (#tables (#result (report ())))
end
