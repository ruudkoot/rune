(* UC1..UC8, UC10, UC12a, UC12b workloads implemented for V7
   (V7Rel over --experimental-records: #lab, {r with ...}, {r where ...},
    r \ {...}, r1 ++ r2, _ordHash, order type). *)

fun v7CivilDateHash (d : CivilDate.t) : word = #hash OrdHash.civilDate d
order type CivilDate.t = CivilDate.compare and v7CivilDateHash

fun v7RationalHash (q : Rational.t) : word = #hash OrdHash.rational q
order type Rational.t = Rational.compare and v7RationalHash

fun v7TermHash (t : Term.t) : word = #hash UcData.termOrdHash t
order type Term.t = Term.compare and v7TermHash

structure UcV7 =
struct
  val variantName = "V7"

  (* ---- Polymorphic Record & Spec Helpers ---- *)

  fun mkKey name attrs get = V7Rel.key name attrs get _ordHash

  fun mkSpec (name, policy, keys, cols, fds) =
    V7Rel.makeSpec {
      name = SOME name,
      policy = policy,
      keys = keys,
      rowEqual = NONE,
      columns = cols,
      fds = fds
    }

  fun dateCol (name : string, get : 'r -> CivilDate.t) : 'r V7Rel.col_desc =
    V7Rel.Col.custom {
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

  fun splitChunks (chunkSize : int) (xs : 'a list) : 'a list list =
    let
      fun takeN (0, rest, acc) = (List.rev acc, rest)
        | takeN (_, [], acc) = (List.rev acc, [])
        | takeN (k, y :: ys, acc) = takeN (k - 1, ys, y :: acc)
      fun loop [] acc = List.rev acc
        | loop ys acc =
            let val (hdChunk, tlRest) = takeN (chunkSize, ys, [])
            in loop tlRest (hdChunk :: acc) end
    in
      loop xs []
    end

  fun makeOrderedTable (workload : string, toRow : 'r -> ParityHarness.cell list, ord : 'r V7Rel.ordered)
                       : ParityHarness.table =
    UcContract.makeTable {
      variant = variantName,
      workload = workload,
      rows = List.map toRow (V7Rel.orderedToList ord)
    }

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division                       *)
  (* ================================================================ *)

  fun runUc1 () : (string * ParityHarness.table) list =
    let
      val kEmpId = mkKey "empId" ["empId"] #empId
      val empSpec = mkSpec ("uc1_emps", V7Rel.EagerHash, [V7Rel.anyKey kEmpId], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.string ("empName", #empName),
        V7Rel.Col.int ("deptId", #deptId),
        V7Rel.Col.real ("salary", #salary),
        V7Rel.Col.bool ("active", #active)
      ], [(["empId"], ["empName", "deptId", "salary", "active"])])
      val empsRel = V7Rel.fromList empSpec UcData.uc1Emps

      val kDeptId = mkKey "deptId" ["deptId"] #deptId
      val deptSpec = mkSpec ("uc1_depts", V7Rel.EagerHash, [V7Rel.anyKey kDeptId], [
        V7Rel.Col.int ("deptId", #deptId),
        V7Rel.Col.string ("deptName", #deptName),
        V7Rel.Col.real ("budget", #budget)
      ], [(["deptId"], ["deptName", "budget"])])
      val deptsRel = V7Rel.fromList deptSpec UcData.uc1Depts

      val kAssign = mkKey "emp_proj" ["empId", "projId"] (fn r => (#empId r, #projId r))
      val assignSpec = mkSpec ("uc1_assign", V7Rel.EagerHash, [V7Rel.anyKey kAssign], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.int ("projId", #projId),
        V7Rel.Col.int ("hours", #hours)
      ], [])
      val assignRel = V7Rel.fromList assignSpec UcData.uc1Assignments

      val kProjId = mkKey "projId" ["projId"] #projId
      val engProjSpec = mkSpec ("uc1_eng_proj", V7Rel.EagerHash, [V7Rel.anyKey kProjId], [
        V7Rel.Col.int ("projId", #projId)
      ], [])
      val engProjRel = V7Rel.fromList engProjSpec UcData.uc1EngProjects

      (* uc01_ra *)
      val activeEmps = V7Rel.select #active empsRel
      val kJoinedId = mkKey "empId" ["empId"] #empId
      val joinedSpec = mkSpec ("uc1_joined", V7Rel.EagerHash, [V7Rel.anyKey kJoinedId], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.string ("empName", #empName),
        V7Rel.Col.int ("deptId", #deptId),
        V7Rel.Col.real ("salary", #salary),
        V7Rel.Col.bool ("active", #active),
        V7Rel.Col.string ("deptName", #deptName),
        V7Rel.Col.real ("budget", #budget)
      ], [])
      val empDept = V7Rel.naturalJoin {
        leftKey = #deptId,
        rightKey = #deptId,
        dict = _ordHash,
        commonAttrs = ["deptId"],
        spec = joinedSpec,
        merge = fn (e, d) => e ++ (d \ {deptId})
      } (activeEmps, deptsRel)

      val kExtId = mkKey "empId" ["empId"] #empId
      val extSpec = mkSpec ("uc1_ext", V7Rel.EagerHash, [V7Rel.anyKey kExtId], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.string ("empName", #empName),
        V7Rel.Col.int ("deptId", #deptId),
        V7Rel.Col.real ("salary", #salary),
        V7Rel.Col.bool ("active", #active),
        V7Rel.Col.string ("deptName", #deptName),
        V7Rel.Col.real ("budget", #budget),
        V7Rel.Col.real ("totalComp", #totalComp)
      ], [])
      val extended = V7Rel.extend {
        newAttr = "totalComp",
        deps = ["salary", "budget"],
        spec = extSpec,
        f = fn r => {r with totalComp = #salary r + 0.01 * #budget r}
      } empDept

      val kRaId = mkKey "empId" ["empId"] #empId
      val raSpec = mkSpec (UcContract.uc01Ra, V7Rel.EagerHash, [V7Rel.anyKey kRaId], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.string ("empName", #empName),
        V7Rel.Col.string ("deptName", #deptName),
        V7Rel.Col.real ("totalComp", #totalComp)
      ], [])
      val raRel = V7Rel.project {
        keep = ["empId", "empName", "deptName", "totalComp"],
        spec = SOME raSpec,
        proj = fn r => {empId = #empId r, empName = #empName r, deptName = #deptName r, totalComp = #totalComp r}
      } extended

      (* Polymorphic emp projection helper *)
      fun projEmpName r = {empId = #empId r, empName = #empName r}
      fun mkEmpNameSpec name =
        let val k = mkKey "empId" ["empId"] #empId
        in mkSpec (name, V7Rel.EagerHash, [V7Rel.anyKey k], [
             V7Rel.Col.int ("empId", #empId),
             V7Rel.Col.string ("empName", #empName)
           ], [])
        end

      val semiRel = V7Rel.project {
        keep = ["empId", "empName"],
        spec = SOME (mkEmpNameSpec UcContract.uc01Semijoin),
        proj = projEmpName
      } (V7Rel.semijoin #empId #empId _ordHash (empsRel, assignRel))

      val antiRel = V7Rel.project {
        keep = ["empId", "empName"],
        spec = SOME (mkEmpNameSpec UcContract.uc01Antijoin),
        proj = projEmpName
      } (V7Rel.antijoin #empId #empId _ordHash (empsRel, assignRel))

      (* uc01_setops: symmetric difference *)
      fun mkSkillSpec name =
        let val k = mkKey "emp_tag" ["empId", "tag"] (fn r => (#empId r, #tag r))
        in mkSpec (name, V7Rel.EagerHash, [V7Rel.anyKey k], [
             V7Rel.Col.int ("empId", #empId),
             V7Rel.Col.string ("tag", #tag)
           ], [])
        end
      val teamARel = V7Rel.fromList (mkSkillSpec "teamA") UcData.uc1SkillTeamA
      val teamBRel = V7Rel.fromList (mkSkillSpec "teamB") UcData.uc1SkillTeamB
      val symDiffRel = V7Rel.difference (V7Rel.union (teamARel, teamBRel), V7Rel.intersect (teamARel, teamBRel))

      (* uc01_divide *)
      val kEp = mkKey "ep" ["empId", "projId"] (fn r => (#empId r, #projId r))
      val epSpec = mkSpec ("uc1_ep", V7Rel.EagerHash, [V7Rel.anyKey kEp], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.int ("projId", #projId)
      ], [])
      val epRel = V7Rel.project {
        keep = ["empId", "projId"],
        spec = SOME epSpec,
        proj = fn r => r \ {hours}
      } assignRel
      val kDivEmp = mkKey "empId" ["empId"] #empId
      val divEmpSpec = mkSpec ("uc1_div_emp", V7Rel.EagerHash, [V7Rel.anyKey kDivEmp], [
        V7Rel.Col.int ("empId", #empId)
      ], [])
      val divWinners = V7Rel.divide {
        groupKey = #empId,
        groupDict = _ordHash,
        matchKey = #projId,
        divKey = #projId,
        matchDict = _ordHash,
        spec = divEmpSpec,
        mkRow = fn r => {empId = #empId r}
      } (epRel, engProjRel)
      val kDivJoin = mkKey "empId" ["empId"] #empId
      val divJoinSpec = mkSpec ("uc1_div_join", V7Rel.EagerHash, [V7Rel.anyKey kDivJoin], [
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.string ("empName", #empName),
        V7Rel.Col.int ("deptId", #deptId),
        V7Rel.Col.real ("salary", #salary),
        V7Rel.Col.bool ("active", #active)
      ], [])
      val divJoined = V7Rel.equijoinOn {
        leftKey = #empId,
        rightKey = #empId,
        dict = _ordHash,
        eqPairs = [("empId", "empId")],
        spec = divJoinSpec,
        merge = fn (w, e) => w ++ (e \ {empId})
      } (divWinners, empsRel)
      val divRel = V7Rel.project {
        keep = ["empId", "empName"],
        spec = SOME (mkEmpNameSpec UcContract.uc01Divide),
        proj = projEmpName
      } divJoined
    in
      [
        (UcContract.uc01Ra, V7Rel.toCanonical {workload = UcContract.uc01Ra} raRel),
        (UcContract.uc01Semijoin, V7Rel.toCanonical {workload = UcContract.uc01Semijoin} semiRel),
        (UcContract.uc01Antijoin, V7Rel.toCanonical {workload = UcContract.uc01Antijoin} antiRel),
        (UcContract.uc01SetOps, V7Rel.toCanonical {workload = UcContract.uc01SetOps} symDiffRel),
        (UcContract.uc01Divide, V7Rel.toCanonical {workload = UcContract.uc01Divide} divRel)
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
      val regSpec = mkSpec ("region", V7Rel.EagerHash, [V7Rel.anyKey kReg], [
        V7Rel.Col.int ("r_regionkey", #r_regionkey),
        V7Rel.Col.string ("r_name", #r_name)
      ], [])
      val regionsRel = V7Rel.fromList regSpec (#regions d)

      val kNat = mkKey "n_nationkey" ["n_nationkey"] #n_nationkey
      val natSpec = mkSpec ("nation", V7Rel.EagerHash, [V7Rel.anyKey kNat], [
        V7Rel.Col.int ("n_nationkey", #n_nationkey),
        V7Rel.Col.string ("n_name", #n_name),
        V7Rel.Col.int ("n_regionkey", #n_regionkey)
      ], [])
      val nationsRel = V7Rel.fromList natSpec (#nations d)

      val kSup = mkKey "s_suppkey" ["s_suppkey"] #s_suppkey
      val supSpec = mkSpec ("supplier", V7Rel.EagerHash, [V7Rel.anyKey kSup], [
        V7Rel.Col.int ("s_suppkey", #s_suppkey),
        V7Rel.Col.string ("s_name", #s_name),
        V7Rel.Col.int ("s_nationkey", #s_nationkey),
        V7Rel.Col.real ("s_acctbal", #s_acctbal)
      ], [])
      val suppliersRel = V7Rel.fromList supSpec (#suppliers d)

      val kCust = mkKey "c_custkey" ["c_custkey"] #c_custkey
      val custSpec = mkSpec ("customer", V7Rel.EagerHash, [V7Rel.anyKey kCust], [
        V7Rel.Col.int ("c_custkey", #c_custkey),
        V7Rel.Col.string ("c_name", #c_name),
        V7Rel.Col.int ("c_nationkey", #c_nationkey),
        V7Rel.Col.string ("c_mktsegment", #c_mktsegment),
        V7Rel.Col.real ("c_acctbal", #c_acctbal)
      ], [])
      val customersRel = V7Rel.fromList custSpec (#customers d)

      val kPart = mkKey "p_partkey" ["p_partkey"] #p_partkey
      val partSpec = mkSpec ("part", V7Rel.EagerHash, [V7Rel.anyKey kPart], [
        V7Rel.Col.int ("p_partkey", #p_partkey),
        V7Rel.Col.string ("p_name", #p_name),
        V7Rel.Col.string ("p_type", #p_type),
        V7Rel.Col.int ("p_size", #p_size),
        V7Rel.Col.real ("p_retailprice", #p_retailprice)
      ], [])
      val partsRel = V7Rel.fromList partSpec (#parts d)

      val kPs = mkKey "ps_key" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val psSpec = mkSpec ("partsupp", V7Rel.EagerHash, [V7Rel.anyKey kPs], [
        V7Rel.Col.int ("ps_partkey", #ps_partkey),
        V7Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V7Rel.Col.int ("ps_availqty", #ps_availqty),
        V7Rel.Col.real ("ps_supplycost", #ps_supplycost)
      ], [])
      val psRel = V7Rel.fromList psSpec (#partsupps d)

      val kOrd = mkKey "o_orderkey" ["o_orderkey"] #o_orderkey
      val ordSpec = mkSpec ("orders", V7Rel.EagerHash, [V7Rel.anyKey kOrd], [
        V7Rel.Col.int ("o_orderkey", #o_orderkey),
        V7Rel.Col.int ("o_custkey", #o_custkey),
        V7Rel.Col.string ("o_orderstatus", #o_orderstatus),
        V7Rel.Col.real ("o_totalprice", #o_totalprice),
        dateCol ("o_orderdate", #o_orderdate),
        V7Rel.Col.int ("o_shippriority", #o_shippriority)
      ], [])

      val kLine = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val lineSpec = mkSpec ("lineitem", V7Rel.EagerHash, [V7Rel.anyKey kLine], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.int ("l_partkey", #l_partkey),
        V7Rel.Col.int ("l_suppkey", #l_suppkey),
        V7Rel.Col.int ("l_linenumber", #l_linenumber),
        V7Rel.Col.real ("l_quantity", #l_quantity),
        V7Rel.Col.real ("l_extendedprice", #l_extendedprice),
        V7Rel.Col.real ("l_discount", #l_discount),
        V7Rel.Col.real ("l_tax", #l_tax),
        V7Rel.Col.string ("l_returnflag", #l_returnflag),
        V7Rel.Col.string ("l_linestatus", #l_linestatus),
        dateCol ("l_shipdate", #l_shipdate),
        dateCol ("l_commitdate", #l_commitdate),
        dateCol ("l_receiptdate", #l_receiptdate)
      ], [])

      (* Shard lineitems into 150-row V7Rel shards for O(N) performance *)
      val lineShards = List.map (V7Rel.fromList lineSpec) (splitChunks 150 (#lineitems d))
      val ordShards = List.map (V7Rel.fromList ordSpec) (splitChunks 150 (#orders d))

      (* ---- uc02_q1 ---- *)
      val kQ1Part = mkKey "rf_ls" ["l_returnflag", "l_linestatus"] (fn r => (#l_returnflag r, #l_linestatus r))
      val q1PartSpec = mkSpec ("q1_part", V7Rel.EagerHash, [V7Rel.anyKey kQ1Part], [
        V7Rel.Col.string ("l_returnflag", #l_returnflag),
        V7Rel.Col.string ("l_linestatus", #l_linestatus),
        V7Rel.Col.real ("sum_qty", #sum_qty),
        V7Rel.Col.real ("sum_base_price", #sum_base_price),
        V7Rel.Col.real ("sum_disc_price", #sum_disc_price),
        V7Rel.Col.real ("sum_charge", #sum_charge),
        V7Rel.Col.real ("sum_disc", #sum_disc),
        V7Rel.Col.int ("count_order", #count_order)
      ], [])
      val q1Combined =
        List.foldl (fn (shard, acc) =>
          let
            val filt = V7Rel.select (fn l => CivilDate.compare (#l_shipdate l, #q1MaxShipDate p) <> GREATER) shard
            val grp = V7Rel.groupBy {
              by = fn l => (#l_returnflag l, #l_linestatus l),
              byAttrs = ["l_returnflag", "l_linestatus"],
              aggAttrs = ["sum_qty", "sum_base_price", "sum_disc_price", "sum_charge", "sum_disc", "count_order"],
              dict = _ordHash,
              spec = q1PartSpec,
              build = fn ((rf, ls), rs) => {
                l_returnflag = rf,
                l_linestatus = ls,
                sum_qty = V7Rel.Agg.run (V7Rel.Agg.sumReal #l_quantity) rs,
                sum_base_price = V7Rel.Agg.run (V7Rel.Agg.sumReal #l_extendedprice) rs,
                sum_disc_price = V7Rel.Agg.run (V7Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs,
                sum_charge = V7Rel.Agg.run (V7Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r) * (1.0 + #l_tax r))) rs,
                sum_disc = V7Rel.Agg.run (V7Rel.Agg.sumReal #l_discount) rs,
                count_order = V7Rel.Agg.run V7Rel.Agg.count rs
              }
            } filt
          in
            List.foldl (fn (row, relAcc) =>
              V7Rel.insertWith (fn (a, b) => {
                l_returnflag = #l_returnflag a,
                l_linestatus = #l_linestatus a,
                sum_qty = #sum_qty a + #sum_qty b,
                sum_base_price = #sum_base_price a + #sum_base_price b,
                sum_disc_price = #sum_disc_price a + #sum_disc_price b,
                sum_charge = #sum_charge a + #sum_charge b,
                sum_disc = #sum_disc a + #sum_disc b,
                count_order = #count_order a + #count_order b
              }) row relAcc) acc (V7Rel.toList grp)
          end) (V7Rel.empty q1PartSpec) lineShards

      val kQ1 = mkKey "rf_ls" ["l_returnflag", "l_linestatus"] (fn r => (#l_returnflag r, #l_linestatus r))
      val q1Spec = mkSpec (UcContract.uc02Q1, V7Rel.EagerHash, [V7Rel.anyKey kQ1], [
        V7Rel.Col.string ("l_returnflag", #l_returnflag),
        V7Rel.Col.string ("l_linestatus", #l_linestatus),
        V7Rel.Col.real ("sum_qty", #sum_qty),
        V7Rel.Col.real ("sum_base_price", #sum_base_price),
        V7Rel.Col.real ("sum_disc_price", #sum_disc_price),
        V7Rel.Col.real ("sum_charge", #sum_charge),
        V7Rel.Col.real ("avg_qty", #avg_qty),
        V7Rel.Col.real ("avg_price", #avg_price),
        V7Rel.Col.real ("avg_disc", #avg_disc),
        V7Rel.Col.int ("count_order", #count_order)
      ], [])
      val q1FinalRel = V7Rel.project {
        keep = ["l_returnflag", "l_linestatus", "sum_qty", "sum_base_price", "sum_disc_price",
                "sum_charge", "avg_qty", "avg_price", "avg_disc", "count_order"],
        spec = SOME q1Spec,
        proj = fn r =>
          let val n = Real.fromInt (#count_order r)
          in
            {
              l_returnflag = #l_returnflag r,
              l_linestatus = #l_linestatus r,
              sum_qty = #sum_qty r,
              sum_base_price = #sum_base_price r,
              sum_disc_price = #sum_disc_price r,
              sum_charge = #sum_charge r,
              avg_qty = #sum_qty r / n,
              avg_price = #sum_base_price r / n,
              avg_disc = #sum_disc r / n,
              count_order = #count_order r
            }
          end
      } q1Combined
      val q1Ord = V7Rel.orderBy (fn r => (#l_returnflag r, #l_linestatus r)) _ordHash q1FinalRel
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
      val q3Custs = V7Rel.select (fn c => #c_mktsegment c = #q3Segment p) customersRel
      val q3OrdsList =
        List.concat (List.map (fn sh =>
          V7Rel.toList (V7Rel.select (fn o1 => CivilDate.compare (#o_orderdate o1, #q3Date p) = LESS) sh)) ordShards)
      val q3OrdsRel = V7Rel.fromList ordSpec q3OrdsList
      val kQ3Co = mkKey "o_orderkey" ["o_orderkey"] #o_orderkey
      val q3CoSpec = mkSpec ("q3_co", V7Rel.EagerHash, [V7Rel.anyKey kQ3Co], [
        V7Rel.Col.int ("o_orderkey", #o_orderkey),
        dateCol ("o_orderdate", #o_orderdate),
        V7Rel.Col.int ("o_shippriority", #o_shippriority)
      ], [])
      val q3Co = V7Rel.equijoinOn {
        leftKey = #c_custkey,
        rightKey = #o_custkey,
        dict = _ordHash,
        eqPairs = [("c_custkey", "o_custkey")],
        spec = q3CoSpec,
        merge = fn (_, o1) => {o_orderkey = #o_orderkey o1, o_orderdate = #o_orderdate o1, o_shippriority = #o_shippriority o1}
      } (q3Custs, q3OrdsRel)
      val kQ3Col = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q3ColSpec = mkSpec ("q3_col", V7Rel.EagerHash, [V7Rel.anyKey kQ3Col], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.int ("l_linenumber", #l_linenumber),
        dateCol ("o_orderdate", #o_orderdate),
        V7Rel.Col.int ("o_shippriority", #o_shippriority),
        V7Rel.Col.real ("l_extendedprice", #l_extendedprice),
        V7Rel.Col.real ("l_discount", #l_discount)
      ], [])
      val q3JoinedList =
        List.concat (List.map (fn sh =>
          let
            val lFilt = V7Rel.select (fn l => CivilDate.compare (#l_shipdate l, #q3Date p) = GREATER) sh
            val j = V7Rel.equijoinOn {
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
            } (q3Co, lFilt)
          in
            V7Rel.toList j
          end) lineShards)
      val q3JoinedRel = V7Rel.fromList q3ColSpec q3JoinedList
      val kQ3Grp = mkKey "q3_grp" ["l_orderkey", "o_orderdate", "o_shippriority"]
                     (fn r => (#l_orderkey r, #o_orderdate r, #o_shippriority r))
      val q3GrpSpec = mkSpec (UcContract.uc02Q3, V7Rel.EagerHash, [V7Rel.anyKey kQ3Grp], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.real ("revenue", #revenue),
        dateCol ("o_orderdate", #o_orderdate),
        V7Rel.Col.int ("o_shippriority", #o_shippriority)
      ], [])
      val q3Grp = V7Rel.groupBy {
        by = fn r => (#l_orderkey r, #o_orderdate r, #o_shippriority r),
        byAttrs = ["l_orderkey", "o_orderdate", "o_shippriority"],
        aggAttrs = ["revenue"],
        dict = _ordHash,
        spec = q3GrpSpec,
        build = fn ((okey, odate, prio), rs) => {
          l_orderkey = okey,
          revenue = V7Rel.Agg.run (V7Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs,
          o_orderdate = odate,
          o_shippriority = prio
        }
      } q3JoinedRel
      val q3Ord = V7Rel.head 10 (V7Rel.orderByCmp (fn (a, b) =>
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
      val q5Reg = V7Rel.select (fn r => #r_name r = #q5Region p) regionsRel
      val kQ5Nat = mkKey "n_nationkey" ["n_nationkey"] #n_nationkey
      val q5NatSpec = mkSpec ("q5_nat", V7Rel.EagerHash, [V7Rel.anyKey kQ5Nat], [
        V7Rel.Col.int ("n_nationkey", #n_nationkey),
        V7Rel.Col.string ("n_name", #n_name)
      ], [])
      val q5Nats = V7Rel.equijoinOn {
        leftKey = #r_regionkey,
        rightKey = #n_regionkey,
        dict = _ordHash,
        eqPairs = [("r_regionkey", "n_regionkey")],
        spec = q5NatSpec,
        merge = fn (_, n) => {n_nationkey = #n_nationkey n, n_name = #n_name n}
      } (q5Reg, nationsRel)
      val kQ5Cust = mkKey "c_custkey" ["c_custkey"] #c_custkey
      val q5CustSpec = mkSpec ("q5_cust", V7Rel.EagerHash, [V7Rel.anyKey kQ5Cust], [
        V7Rel.Col.int ("c_custkey", #c_custkey),
        V7Rel.Col.int ("n_nationkey", #n_nationkey),
        V7Rel.Col.string ("n_name", #n_name)
      ], [])
      val q5Custs = V7Rel.equijoinOn {
        leftKey = #n_nationkey,
        rightKey = #c_nationkey,
        dict = _ordHash,
        eqPairs = [("n_nationkey", "c_nationkey")],
        spec = q5CustSpec,
        merge = fn (n, c) => {c_custkey = #c_custkey c, n_nationkey = #n_nationkey n, n_name = #n_name n}
      } (q5Nats, customersRel)
      val q5OrdsList =
        List.concat (List.map (fn sh =>
          V7Rel.toList (V7Rel.select (fn o1 =>
            CivilDate.compare (#o_orderdate o1, #q5StartDate p) <> LESS andalso
            CivilDate.compare (#o_orderdate o1, #q5EndDate p) = LESS) sh)) ordShards)
      val q5OrdsRel = V7Rel.fromList ordSpec q5OrdsList
      val kQ5Co = mkKey "o_orderkey" ["o_orderkey"] #o_orderkey
      val q5CoSpec = mkSpec ("q5_co", V7Rel.EagerHash, [V7Rel.anyKey kQ5Co], [
        V7Rel.Col.int ("o_orderkey", #o_orderkey),
        V7Rel.Col.int ("n_nationkey", #n_nationkey),
        V7Rel.Col.string ("n_name", #n_name)
      ], [])
      val q5Co = V7Rel.equijoinOn {
        leftKey = #c_custkey,
        rightKey = #o_custkey,
        dict = _ordHash,
        eqPairs = [("c_custkey", "o_custkey")],
        spec = q5CoSpec,
        merge = fn (c, o1) => {o_orderkey = #o_orderkey o1, n_nationkey = #n_nationkey c, n_name = #n_name c}
      } (q5Custs, q5OrdsRel)
      val kQ5Line = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q5LineSpec = mkSpec ("q5_col", V7Rel.EagerHash, [V7Rel.anyKey kQ5Line], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.int ("l_linenumber", #l_linenumber),
        V7Rel.Col.int ("l_suppkey", #l_suppkey),
        V7Rel.Col.int ("n_nationkey", #n_nationkey),
        V7Rel.Col.string ("n_name", #n_name),
        V7Rel.Col.real ("l_extendedprice", #l_extendedprice),
        V7Rel.Col.real ("l_discount", #l_discount)
      ], [])
      val q5ColList =
        List.concat (List.map (fn sh =>
          V7Rel.toList (V7Rel.equijoinOn {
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
          } (q5Co, sh))) lineShards)
      val q5ColRel = V7Rel.fromList q5LineSpec q5ColList
      val q5Full = V7Rel.semijoin (fn r => (#l_suppkey r, #n_nationkey r))
                                  (fn s => (#s_suppkey s, #s_nationkey s))
                                  _ordHash (q5ColRel, suppliersRel)
      val kQ5Grp = mkKey "n_name" ["n_name"] #n_name
      val q5GrpSpec = mkSpec (UcContract.uc02Q5, V7Rel.EagerHash, [V7Rel.anyKey kQ5Grp], [
        V7Rel.Col.string ("n_name", #n_name),
        V7Rel.Col.real ("revenue", #revenue)
      ], [])
      val q5Grp = V7Rel.groupBy {
        by = #n_name,
        byAttrs = ["n_name"],
        aggAttrs = ["revenue"],
        dict = _ordHash,
        spec = q5GrpSpec,
        build = fn (nm, rs) => {
          n_name = nm,
          revenue = V7Rel.Agg.run (V7Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs
        }
      } q5Full
      val q5Ord = V7Rel.orderByCmp (fn (a, b) =>
        case #compare OrdHash.realTotal (#revenue b, #revenue a) of
          EQUAL => String.compare (#n_name a, #n_name b)
        | ord => ord) q5Grp
      val q5Table = makeOrderedTable (UcContract.uc02Q5, fn r => [
        ParityHarness.CStr (#n_name r),
        ParityHarness.CReal (#revenue r)
      ], q5Ord)

      (* ---- uc02_q9 ---- *)
      val q9Parts = V7Rel.select (fn pt => containsSubstr (#q9PartSubstr p, #p_name pt)) partsRel
      val kQ9Pps = mkKey "pps" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val q9PpsSpec = mkSpec ("q9_pps", V7Rel.EagerHash, [V7Rel.anyKey kQ9Pps], [
        V7Rel.Col.int ("ps_partkey", #ps_partkey),
        V7Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V7Rel.Col.real ("ps_supplycost", #ps_supplycost)
      ], [])
      val q9Pps = V7Rel.equijoinOn {
        leftKey = #p_partkey,
        rightKey = #ps_partkey,
        dict = _ordHash,
        eqPairs = [("p_partkey", "ps_partkey")],
        spec = q9PpsSpec,
        merge = fn (_, ps) => {ps_partkey = #ps_partkey ps, ps_suppkey = #ps_suppkey ps, ps_supplycost = #ps_supplycost ps}
      } (q9Parts, psRel)
      val kQ9PpsSup = mkKey "pps_s" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val q9PpsSupSpec = mkSpec ("q9_pps_sup", V7Rel.EagerHash, [V7Rel.anyKey kQ9PpsSup], [
        V7Rel.Col.int ("ps_partkey", #ps_partkey),
        V7Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V7Rel.Col.real ("ps_supplycost", #ps_supplycost),
        V7Rel.Col.int ("s_nationkey", #s_nationkey)
      ], [])
      val q9PpsSup = V7Rel.equijoinOn {
        leftKey = #ps_suppkey,
        rightKey = #s_suppkey,
        dict = _ordHash,
        eqPairs = [("ps_suppkey", "s_suppkey")],
        spec = q9PpsSupSpec,
        merge = fn (x, s) => {x with s_nationkey = #s_nationkey s}
      } (q9Pps, suppliersRel)
      val kQ9PpsNat = mkKey "pps_n" ["ps_partkey", "ps_suppkey"] (fn r => (#ps_partkey r, #ps_suppkey r))
      val q9PpsNatSpec = mkSpec ("q9_pps_nat", V7Rel.EagerHash, [V7Rel.anyKey kQ9PpsNat], [
        V7Rel.Col.int ("ps_partkey", #ps_partkey),
        V7Rel.Col.int ("ps_suppkey", #ps_suppkey),
        V7Rel.Col.real ("ps_supplycost", #ps_supplycost),
        V7Rel.Col.string ("nation", #nation)
      ], [])
      val q9PpsNat = V7Rel.equijoinOn {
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
      val q9LineSpec = mkSpec ("q9_line", V7Rel.EagerHash, [V7Rel.anyKey kQ9Line], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.int ("l_linenumber", #l_linenumber),
        V7Rel.Col.string ("nation", #nation),
        V7Rel.Col.real ("amount", #amount)
      ], [])
      val q9LineList =
        List.concat (List.map (fn sh =>
          V7Rel.toList (V7Rel.equijoinOn {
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
          } (q9PpsNat, sh))) lineShards)
      val q9LineRel = V7Rel.fromList q9LineSpec q9LineList
      val kQ9Ord = mkKey "q9_lo" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q9LoSpec = mkSpec ("q9_lo", V7Rel.EagerHash, [V7Rel.anyKey kQ9Ord], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.int ("l_linenumber", #l_linenumber),
        V7Rel.Col.string ("nation", #nation),
        V7Rel.Col.int ("o_year", #o_year),
        V7Rel.Col.real ("amount", #amount)
      ], [])
      val q9LoList =
        List.concat (List.map (fn sh =>
          V7Rel.toList (V7Rel.equijoinOn {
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
          } (q9LineRel, sh))) ordShards)
      val q9LoRel = V7Rel.fromList q9LoSpec q9LoList
      val kQ9Grp = mkKey "q9_grp" ["nation", "o_year"] (fn r => (#nation r, #o_year r))
      val q9GrpSpec = mkSpec (UcContract.uc02Q9, V7Rel.EagerHash, [V7Rel.anyKey kQ9Grp], [
        V7Rel.Col.string ("nation", #nation),
        V7Rel.Col.int ("o_year", #o_year),
        V7Rel.Col.real ("sum_profit", #sum_profit)
      ], [])
      val q9Grp = V7Rel.groupBy {
        by = fn r => (#nation r, #o_year r),
        byAttrs = ["nation", "o_year"],
        aggAttrs = ["sum_profit"],
        dict = _ordHash,
        spec = q9GrpSpec,
        build = fn ((nat, yr), rs) => {
          nation = nat,
          o_year = yr,
          sum_profit = V7Rel.Agg.run (V7Rel.Agg.sumReal #amount) rs
        }
      } q9LoRel
      val q9Ord = V7Rel.orderByCmp (fn (a, b) =>
        case String.compare (#nation a, #nation b) of
          EQUAL => Int.compare (#o_year b, #o_year a)
        | ord => ord) q9Grp
      val q9Table = makeOrderedTable (UcContract.uc02Q9, fn r => [
        ParityHarness.CStr (#nation r),
        ParityHarness.CInt (IntInf.fromInt (#o_year r)),
        ParityHarness.CReal (#sum_profit r)
      ], q9Ord)

      (* ---- uc02_q21 ---- *)
      val q21Nat = V7Rel.select (fn n => #n_name n = #q21Nation p) nationsRel
      val q21Sups = V7Rel.semijoin #s_nationkey #n_nationkey _ordHash (suppliersRel, q21Nat)
      val q21OrdsFList =
        List.concat (List.map (fn sh =>
          V7Rel.toList (V7Rel.select (fn o1 => #o_orderstatus o1 = "F") sh)) ordShards)
      val q21OrdsF = V7Rel.fromList ordSpec q21OrdsFList
      val kQ21Cand = mkKey "l_key" ["l_orderkey", "l_linenumber"] (fn r => (#l_orderkey r, #l_linenumber r))
      val q21CandSpec = mkSpec ("q21_cand", V7Rel.EagerHash, [V7Rel.anyKey kQ21Cand], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey),
        V7Rel.Col.int ("l_linenumber", #l_linenumber),
        V7Rel.Col.string ("s_name", #s_name)
      ], [])
      val q21CandList =
        List.concat (List.map (fn sh =>
          let
            val late = V7Rel.select (fn l => CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) sh
            val j1 = V7Rel.equijoinOn {
              leftKey = #s_suppkey,
              rightKey = #l_suppkey,
              dict = _ordHash,
              eqPairs = [("s_suppkey", "l_suppkey")],
              spec = q21CandSpec,
              merge = fn (s, l) => {l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l, s_name = #s_name s}
            } (q21Sups, late)
          in
            V7Rel.toList (V7Rel.semijoin #l_orderkey #o_orderkey _ordHash (j1, q21OrdsF))
          end) lineShards)
      val q21CandRel = V7Rel.fromList q21CandSpec q21CandList

      (* Partition all lineitems by l_orderkey using O(N) orderedFromList + partitionBy *)
      val allLinesOrd = V7Rel.orderedFromList lineSpec (#lineitems d)
      val linesByOrder = V7Rel.partitionBy #l_orderkey _ordHash allLinesOrd
      val kOrdKey = mkKey "o_key" ["l_orderkey"] #l_orderkey
      val ordKeySpec = mkSpec ("ord_keys", V7Rel.EagerHash, [V7Rel.anyKey kOrdKey], [
        V7Rel.Col.int ("l_orderkey", #l_orderkey)
      ], [])
      val (multiSupKeys, multiLateSupKeys) =
        List.foldl (fn ((ok, partOrd), (msAcc, mlsAcc)) =>
          let
            val rows = V7Rel.orderedToList partOrd
            val nSup = V7Rel.Agg.run (V7Rel.Agg.countDistinct #l_suppkey _ordHash) rows
            val lateRows = List.filter (fn l => CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) rows
            val nLateSup = V7Rel.Agg.run (V7Rel.Agg.countDistinct #l_suppkey _ordHash) lateRows
            val msAcc' = if nSup >= 2 then {l_orderkey = ok} :: msAcc else msAcc
            val mlsAcc' = if nLateSup >= 2 then {l_orderkey = ok} :: mlsAcc else mlsAcc
          in
            (msAcc', mlsAcc')
          end) ([], []) linesByOrder
      val multiSupRel = V7Rel.fromList ordKeySpec multiSupKeys
      val multiLateSupRel = V7Rel.fromList ordKeySpec multiLateSupKeys
      val q21Filtered =
        V7Rel.antijoin #l_orderkey #l_orderkey _ordHash
          (V7Rel.semijoin #l_orderkey #l_orderkey _ordHash (q21CandRel, multiSupRel),
           multiLateSupRel)
      val kQ21Grp = mkKey "s_name" ["s_name"] #s_name
      val q21GrpSpec = mkSpec (UcContract.uc02Q21, V7Rel.EagerHash, [V7Rel.anyKey kQ21Grp], [
        V7Rel.Col.string ("s_name", #s_name),
        V7Rel.Col.int ("numwait", #numwait)
      ], [])
      val q21Grp = V7Rel.groupBy {
        by = #s_name,
        byAttrs = ["s_name"],
        aggAttrs = ["numwait"],
        dict = _ordHash,
        spec = q21GrpSpec,
        build = fn (sn, rs) => {s_name = sn, numwait = V7Rel.Agg.run V7Rel.Agg.count rs}
      } q21Filtered
      val q21Ord = V7Rel.head 100 (V7Rel.orderByCmp (fn (a, b) =>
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
      val kBranch = mkKey "branch" ["branch"] #branch
      val accSpec = mkSpec ("uc3_accounts", V7Rel.LazyMemo, [V7Rel.anyKey kAccId], [
        V7Rel.Col.int ("accountId", #accountId),
        V7Rel.Col.string ("branch", #branch),
        V7Rel.Col.int ("tier", #tier),
        V7Rel.Col.real ("balance", #balance),
        V7Rel.Col.string ("status", #status)
      ], [(["accountId"], ["branch", "tier", "balance", "status"])])

      (* Build r0 in chunks or single fromList (2000 rows: build via 200-row chunks? No, single r0 needed for rangeLookup/lookup/insert!) *)
      val r0 = V7Rel.fromList accSpec UcData.uc3InitialAccounts

      fun applyOp (op1, rel) =
        case op1 of
          UcData.OInsert a => V7Rel.insert a rel
        | UcData.OUpsert a => V7Rel.upsert a rel
        | UcData.ODelete id => V7Rel.delete (fn r => #accountId r = id) rel

      val r1 = List.foldl applyOp r0 UcData.uc3Batch

      val {lo, hi} = UcData.uc3RangeBounds
      val ranged = V7Rel.rangeLookup kAccId (SOME lo) (SOME hi) r1
      val nycRanged = List.filter (fn r => #branch r = UcData.uc3SecondaryBranch) ranged
      val oltpOrd = V7Rel.orderBy #accountId _ordHash (V7Rel.fromList accSpec nycRanged)
      val oltpTable = makeOrderedTable (UcContract.uc03Oltp, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#accountId r)),
        ParityHarness.CStr (#branch r),
        ParityHarness.CInt (IntInf.fromInt (#tier r)),
        ParityHarness.CReal (#balance r),
        ParityHarness.CStr (#status r)
      ], oltpOrd)

      fun sumBalance rel =
        List.foldl (fn (r, s) => s + #balance r) 0.0 (V7Rel.toList rel)

      val probeHits =
        List.length (List.filter (fn k => not (List.null (V7Rel.lookup kAccId k r0))) UcData.uc3ProbeKeys)

      val conflictCaught =
        (ignore (V7Rel.insert UcData.uc3ConflictRow r0); false)
        handle V7Rel.KeyConflict _ => true

      val idempOk =
        V7Rel.size (V7Rel.insert UcData.uc3IdempotentRow r0) = V7Rel.size r0

      (* Also exercise secondary lazy index on kBranch *)
      val _ = V7Rel.lookup kBranch UcData.uc3SecondaryBranch r1

      val kMetric = mkKey "metric" ["metric"] #metric
      val snapSpec = mkSpec (UcContract.uc03Snapshot, V7Rel.EagerHash, [V7Rel.anyKey kMetric], [
        V7Rel.Col.string ("metric", #metric),
        V7Rel.Col.int ("intVal", #intVal),
        V7Rel.Col.real ("realVal", #realVal)
      ], [])
      val snapRel = V7Rel.fromList snapSpec [
        {metric = "before_batch_count", intVal = V7Rel.size r0, realVal = sumBalance r0},
        {metric = "after_batch_count", intVal = V7Rel.size r1, realVal = sumBalance r1},
        {metric = "probe_found_count", intVal = probeHits, realVal = 0.0},
        {metric = "conflict_caught", intVal = if conflictCaught andalso idempOk then 1 else 0, realVal = 0.0}
      ]
    in
      [
        (UcContract.uc03Oltp, oltpTable),
        (UcContract.uc03Snapshot, V7Rel.toCanonical {workload = UcContract.uc03Snapshot} snapRel)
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
      val rawSpec = mkSpec ("uc4_raw", V7Rel.EagerHash, [V7Rel.anyKey kId], [
        V7Rel.Col.int ("id", #id),
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.string ("product", #product),
        V7Rel.Col.realOpt ("amount", #amount),
        V7Rel.Col.stringOpt ("note", #note)
      ], [])

      val rawRel = V7Rel.fromCsv {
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

      (* Drop note = "Drop if null" *)
      val notDropped = V7Rel.dropMissing (fn r => #note r <> SOME "Drop if null") rawRel

      (* Deduplicate on (region, product, amount, note) keeping lowest id *)
      val sortedById = V7Rel.toRel rawSpec (V7Rel.orderBy #id _ordHash notDropped)
      val dedupRel = V7Rel.dropDuplicates
        (fn r => (#region r, #product r, #amount r, #note r))
        _ordHash V7Rel.KeepFirst sortedById

      (* Fill missing note with "N/A" *)
      val noteFilled = V7Rel.fillMissing (fn r =>
        case #note r of
          SOME _ => r
        | NONE => {r where note = SOME "N/A"}) dedupRel

      (* Compute group mean of finite non-missing amount per product *)
      val kProd = mkKey "product" ["product"] #product
      val gmSpec = mkSpec ("uc4_gmeans", V7Rel.EagerHash, [V7Rel.anyKey kProd], [
        V7Rel.Col.string ("product", #product),
        V7Rel.Col.real ("meanAmt", #meanAmt)
      ], [])
      val finiteRows = V7Rel.select (fn r => Option.isSome (#amount r)) noteFilled
      val gmeansRel = V7Rel.groupBy {
        by = #product,
        byAttrs = ["product"],
        aggAttrs = ["meanAmt"],
        dict = _ordHash,
        spec = gmSpec,
        build = fn (prod, rs) => {
          product = prod,
          meanAmt = V7Rel.Agg.run (V7Rel.Agg.mean (fn r => valOf (#amount r))) rs
        }
      } finiteRows

      fun getGroupMean prod =
        case V7Rel.lookup kProd prod gmeansRel of
          [g] => #meanAmt g
        | _ => 0.0

      val amtFilled = V7Rel.fillMissing (fn r =>
        case #amount r of
          SOME _ => r
        | NONE => {r where amount = SOME (getGroupMean (#product r))}) noteFilled

      val kEtlId = mkKey "id" ["id"] #id
      val etlSpec = mkSpec (UcContract.uc04Etl, V7Rel.EagerHash, [V7Rel.anyKey kEtlId], [
        V7Rel.Col.int ("id", #id),
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.string ("product", #product),
        V7Rel.Col.real ("amount", #amount),
        V7Rel.Col.string ("note", #note)
      ], [])
      val etlRel = V7Rel.project {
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
      val rawFinite = Vector.fromList (List.mapPartial #amount (V7Rel.toList rawRel))
      val cleanAll = Vector.fromList (List.map #amount (V7Rel.toList etlRel))
      val sRaw = Stats.summarize rawFinite
      val sClean = Stats.summarize cleanAll
      val kDesc = mkKey "metric" ["metric"] #metric
      val descSpec = mkSpec (UcContract.uc04Describe, V7Rel.EagerHash, [V7Rel.anyKey kDesc], [
        V7Rel.Col.string ("metric", #metric),
        V7Rel.Col.int ("count", #count),
        V7Rel.Col.real ("mean", #mean),
        V7Rel.Col.real ("std", #std),
        V7Rel.Col.real ("min", #min),
        V7Rel.Col.real ("median", #median),
        V7Rel.Col.real ("max", #max)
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
      val descRel = V7Rel.fromList descSpec [
        mkDescRow ("amount_raw", sRaw),
        mkDescRow ("amount_clean", sClean)
      ]

      (* uc04_pivot *)
      val kRegProd = mkKey "rp" ["region", "product"] (fn r => (#region r, #product r))
      val pivSrcSpec = mkSpec ("uc4_piv_src", V7Rel.EagerHash, [V7Rel.anyKey kRegProd], [
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.string ("product", #product),
        V7Rel.Col.real ("sales", #sales)
      ], [])
      val pivSrc = V7Rel.fromList pivSrcSpec UcData.uc4StaticPivotRows

      val kReg = mkKey "region" ["region"] #region
      val pivSpec = mkSpec (UcContract.uc04Pivot, V7Rel.EagerHash, [V7Rel.anyKey kReg], [
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.real ("Laptop", #Laptop),
        V7Rel.Col.real ("Phone", #Phone),
        V7Rel.Col.real ("Tablet", #Tablet)
      ], [])
      val pivotRel = V7Rel.pivot {
        rowKey = #region,
        rowDict = _ordHash,
        colSelector = #product,
        colValues = (op=, ["Laptop", "Phone", "Tablet"]),
        agg = V7Rel.Agg.sumReal #sales,
        spec = pivSpec,
        build = fn (reg, [lap, ph, tab]) => {region = reg, Laptop = lap, Phone = ph, Tablet = tab}
                 | (reg, _) => {region = reg, Laptop = 0.0, Phone = 0.0, Tablet = 0.0}
      } pivSrc

      (* uc04_melt *)
      val kMelt = mkKey "rp" ["region", "product"] (fn r => (#region r, #product r))
      val meltSpec = mkSpec (UcContract.uc04Melt, V7Rel.EagerHash, [V7Rel.anyKey kMelt], [
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.string ("product", #product),
        V7Rel.Col.real ("sales", #sales)
      ], [])
      val meltRel = V7Rel.melt {
        spec = meltSpec,
        cols = [("Laptop", #Laptop), ("Phone", #Phone), ("Tablet", #Tablet)],
        build = fn (r, prod, sales) => {region = #region r, product = prod, sales = sales}
      } pivotRel

      (* uc04_explode *)
      val kItem = mkKey "itemId" ["itemId"] #itemId
      val nestedSpec = mkSpec ("uc4_nested", V7Rel.EagerHash, [V7Rel.anyKey kItem], [
        V7Rel.Col.int ("itemId", #itemId),
        V7Rel.Col.string ("title", #title)
      ], [])
      val nestedRel = V7Rel.fromList nestedSpec UcData.uc4NestedTagRows
      val kExp = mkKey "item_tag" ["itemId", "tag"] (fn r => (#itemId r, #tag r))
      val expSpec = mkSpec (UcContract.uc04Explode, V7Rel.EagerHash, [V7Rel.anyKey kExp], [
        V7Rel.Col.int ("itemId", #itemId),
        V7Rel.Col.string ("tag", #tag)
      ], [])
      val explodeRel = V7Rel.explode {
        spec = expSpec,
        items = #tags,
        build = fn (r, tag) => {itemId = #itemId r, tag = tag}
      } nestedRel
    in
      [
        (UcContract.uc04Etl, V7Rel.toCanonical {workload = UcContract.uc04Etl} etlRel),
        (UcContract.uc04Describe, V7Rel.toCanonical {workload = UcContract.uc04Describe} descRel),
        (UcContract.uc04Pivot, V7Rel.toCanonical {workload = UcContract.uc04Pivot} pivotRel),
        (UcContract.uc04Melt, V7Rel.toCanonical {workload = UcContract.uc04Melt} meltRel),
        (UcContract.uc04Explode, V7Rel.toCanonical {workload = UcContract.uc04Explode} explodeRel)
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series (NYSE + PlotCalendar)      *)
  (* ================================================================ *)

  fun runUc5 () : (string * ParityHarness.table) list =
    let
      (* uc05_asof *)
      val kQ = mkKey "quoteId" ["quoteId"] #quoteId
      val qSpec = mkSpec ("uc5_quotes", V7Rel.EagerHash, [V7Rel.anyKey kQ], [
        V7Rel.Col.int ("quoteId", #quoteId),
        V7Rel.Col.string ("symbol", #symbol),
        V7Rel.Col.int ("tsMs", #tsMs),
        V7Rel.Col.real ("bidPx", #bidPx),
        V7Rel.Col.real ("askPx", #askPx)
      ], [])
      val kT = mkKey "tradeId" ["tradeId"] #tradeId
      val tSpec = mkSpec ("uc5_trades", V7Rel.EagerHash, [V7Rel.anyKey kT], [
        V7Rel.Col.int ("tradeId", #tradeId),
        V7Rel.Col.string ("symbol", #symbol),
        V7Rel.Col.int ("tsMs", #tsMs),
        V7Rel.Col.real ("tradePx", #tradePx),
        V7Rel.Col.int ("qty", #qty)
      ], [])
      val kAsof = mkKey "tradeId" ["tradeId"] #tradeId
      val asofSpec = mkSpec (UcContract.uc05Asof, V7Rel.EagerHash, [V7Rel.anyKey kAsof], [
        V7Rel.Col.int ("tradeId", #tradeId),
        V7Rel.Col.string ("symbol", #symbol),
        V7Rel.Col.int ("tsMs", #tsMs),
        V7Rel.Col.real ("tradePx", #tradePx),
        V7Rel.Col.realOpt ("bidPx", #bidPx)
      ], [])
      val quotesOrd = V7Rel.orderBy #tsMs _ordHash (V7Rel.fromList qSpec UcData.uc5Quotes)
      val tradesOrd = V7Rel.orderBy #tsMs _ordHash (V7Rel.fromList tSpec UcData.uc5Trades)
      val asofRaw = V7Rel.asofJoin {
        direction = V7Rel.Backward,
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
      val asofOrd = V7Rel.orderBy (fn r => (#symbol r, #tradeId r)) _ordHash (V7Rel.toRel asofSpec asofRaw)
      val asofTable = makeOrderedTable (UcContract.uc05Asof, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#tradeId r)),
        ParityHarness.CStr (#symbol r),
        ParityHarness.CInt (IntInf.fromInt (#tsMs r)),
        ParityHarness.CReal (#tradePx r),
        case #bidPx r of NONE => ParityHarness.CNull | SOME px => ParityHarness.CReal px
      ], asofOrd)

      (* uc05_ohlcv *)
      val kBar = mkKey "sds" ["symbol", "date", "seq"] (fn r => (#symbol r, #date r, #seq r))
      val barSpec = mkSpec ("uc5_bars", V7Rel.EagerHash, [V7Rel.anyKey kBar], [
        V7Rel.Col.string ("symbol", #symbol),
        dateCol ("date", #date),
        V7Rel.Col.int ("seq", #seq),
        V7Rel.Col.real ("price", #price),
        V7Rel.Col.real ("volume", #volume)
      ], [])
      val barsRel = V7Rel.fromList barSpec UcData.uc5IntradayBars
      val kOhlc = mkKey "sd" ["symbol", "date"] (fn r => (#symbol r, #date r))
      val ohlcSpec = mkSpec (UcContract.uc05Ohlcv, V7Rel.EagerHash, [V7Rel.anyKey kOhlc], [
        V7Rel.Col.string ("symbol", #symbol),
        dateCol ("date", #date),
        V7Rel.Col.real ("open", #openPx),
        V7Rel.Col.real ("high", #high),
        V7Rel.Col.real ("low", #low),
        V7Rel.Col.real ("close", #close),
        V7Rel.Col.real ("volume", #volume)
      ], [])
      val ohlcRel = V7Rel.groupBy {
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
              high = V7Rel.Agg.run (V7Rel.Agg.maxReal #price) sorted,
              low = V7Rel.Agg.run (V7Rel.Agg.minReal #price) sorted,
              close = #price last,
              volume = V7Rel.Agg.run (V7Rel.Agg.sumReal #volume) sorted
            }
          end
      } barsRel
      val ohlcOrd = V7Rel.orderBy (fn r => (#symbol r, #date r)) _ordHash ohlcRel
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
      val parts = V7Rel.partitionBy #symbol _ordHash ohlcOrd
      val kWin = mkKey "sd" ["symbol", "date"] (fn r => (#symbol r, #date r))
      val winSpec = mkSpec (UcContract.uc05Window, V7Rel.EagerHash, [V7Rel.anyKey kWin], [
        V7Rel.Col.string ("symbol", #symbol),
        dateCol ("date", #date),
        V7Rel.Col.real ("close", #close),
        V7Rel.Col.real ("prevClose", #prevClose),
        V7Rel.Col.real ("ret", #ret),
        V7Rel.Col.real ("sma20", #sma20),
        V7Rel.Col.real ("vol20", #vol20),
        V7Rel.Col.real ("drawdown", #drawdown),
        V7Rel.Col.int ("rank", #rank)
      ], [])

      val aaplChartRef : {dates : CivilDate.t list, closes : real list, sma20 : real list, vol20 : real list} option ref = ref NONE

      fun computePartition (sym, pOrd) =
        let
          val rows = V7Rel.orderedToList pOrd
          val prevs = V7Rel.lag 1 #close pOrd
          val sma20s = V7Rel.rolling 20 (fn xs => V7Rel.Agg.run (V7Rel.Agg.mean #close) xs) pOrd
          val vol20s = V7Rel.rolling 20 (fn xs =>
            if List.length xs < 2 then 0.0
            else #sd (Stats.summarize (Vector.fromList (List.map #close xs)))) pOrd
          val cummaxs = V7Rel.cummax #close pOrd

          (* Rank of close DESC within symbol *)
          val descOrd = V7Rel.orderByDesc #close _ordHash (V7Rel.toRel ohlcSpec pOrd)
          val descRows = V7Rel.orderedToList descOrd
          val descRanks = V7Rel.rank #close _ordHash descOrd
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
                      sma20 = sm,
                      vol20 = vl,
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
                sma20 = List.drop (sma20s, Int.min (19, List.length sma20s)),
                vol20 = List.drop (vol20s, Int.min (19, List.length vol20s))
              }
            else ()
        in
          outRows
        end

      val allWinRows = List.concat (List.map computePartition parts)
      val winOrd = V7Rel.orderBy (fn r => (#symbol r, #date r)) _ordHash (V7Rel.fromList winSpec allWinRows)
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
            ignore (UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v7.svg" chartData)
        | NONE => ()
    in
      [
        (UcContract.uc05Asof, asofTable),
        (UcContract.uc05Ohlcv, ohlcTable),
        (UcContract.uc05Window, winTable)
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog Fixpoint          *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val kEdge = mkKey "edge" ["src", "dst"] (fn e => (#src e, #dst e))
      val edgeSpec = mkSpec ("uc6_edges", V7Rel.EagerHash, [V7Rel.anyKey kEdge], [
        V7Rel.Col.int ("src", #src),
        V7Rel.Col.int ("dst", #dst)
      ], [])
      val edges = V7Rel.fromList edgeSpec UcData.uc6GraphEdges
      val fwd = V7Rel.select (fn e => #src e < #dst e) edges
      val bwd = V7Rel.select (fn e => #src e > #dst e) edges

      (* uc06_triangles *)
      val kTri = mkKey "tri" ["x", "y", "z"] (fn r => (#x r, #y r, #z r))
      val triSpec = mkSpec (UcContract.uc06Triangles, V7Rel.EagerHash, [V7Rel.anyKey kTri], [
        V7Rel.Col.int ("x", #x),
        V7Rel.Col.int ("y", #y),
        V7Rel.Col.int ("z", #z)
      ], [])
      val wedges = V7Rel.equijoinOn {
        leftKey = #dst,
        rightKey = #src,
        dict = _ordHash,
        eqPairs = [("dst", "src")],
        spec = triSpec,
        merge = fn (e1, e2) => {x = #src e1, y = #dst e1, z = #dst e2}
      } (fwd, fwd)
      val triRel = V7Rel.semijoin (fn r => (#z r, #x r)) (fn e => (#src e, #dst e)) _ordHash (wedges, bwd)

      (* uc06_4cliques *)
      val cliq3 = V7Rel.semijoin (fn r => (#x r, #z r)) (fn e => (#src e, #dst e)) _ordHash (wedges, fwd)
      val kQ4 = mkKey "q4" ["a", "b", "c", "d"] (fn r => (#a r, #b r, #c r, #d r))
      val q4Spec = mkSpec (UcContract.uc06Cliques4, V7Rel.EagerHash, [V7Rel.anyKey kQ4], [
        V7Rel.Col.int ("a", #a),
        V7Rel.Col.int ("b", #b),
        V7Rel.Col.int ("c", #c),
        V7Rel.Col.int ("d", #d)
      ], [])
      val cand4 = V7Rel.equijoinOn {
        leftKey = #z,
        rightKey = #src,
        dict = _ordHash,
        eqPairs = [("z", "src")],
        spec = q4Spec,
        merge = fn (t, e) => {a = #x t, b = #y t, c = #z t, d = #dst e}
      } (cliq3, fwd)
      val cliq4Rel =
        V7Rel.semijoin (fn r => (#b r, #d r)) (fn e => (#src e, #dst e)) _ordHash
          (V7Rel.semijoin (fn r => (#a r, #d r)) (fn e => (#src e, #dst e)) _ordHash (cand4, fwd), fwd)

      (* uc06_diamonds *)
      val kAbc = mkKey "abc" ["a", "b", "c"] (fn r => (#a r, #b r, #c r))
      val abcSpec = mkSpec ("uc6_abc", V7Rel.EagerHash, [V7Rel.anyKey kAbc], [
        V7Rel.Col.int ("a", #a),
        V7Rel.Col.int ("b", #b),
        V7Rel.Col.int ("c", #c)
      ], [])
      val abcs = V7Rel.select (fn r =>
        #b r < #c r andalso #a r <> #b r andalso #a r <> #c r) (V7Rel.equijoinOn {
          leftKey = #src,
          rightKey = #src,
          dict = _ordHash,
          eqPairs = [("src", "src")],
          spec = abcSpec,
          merge = fn (e1, e2) => {a = #src e1, b = #dst e1, c = #dst e2}
        } (edges, edges))
      val kDiam = mkKey "diam" ["a", "b", "c", "d"] (fn r => (#a r, #b r, #c r, #d r))
      val diamSpec = mkSpec (UcContract.uc06Diamonds, V7Rel.EagerHash, [V7Rel.anyKey kDiam], [
        V7Rel.Col.int ("a", #a),
        V7Rel.Col.int ("b", #b),
        V7Rel.Col.int ("c", #c),
        V7Rel.Col.int ("d", #d)
      ], [])
      val candDiams = V7Rel.select (fn r =>
        #a r <> #d r andalso #b r <> #d r andalso #c r <> #d r) (V7Rel.equijoinOn {
          leftKey = #b,
          rightKey = #src,
          dict = _ordHash,
          eqPairs = [("b", "src")],
          spec = diamSpec,
          merge = fn (t, e) => {t with d = #dst e}
        } (abcs, edges))
      val diamRel = V7Rel.semijoin (fn r => (#c r, #d r)) (fn e => (#src e, #dst e)) _ordHash (candDiams, edges)

      (* uc06_reach: semi-naive transitive closure *)
      val kReach = mkKey "reach" ["src", "dst"] (fn r => (#src r, #dst r))
      val reachSpec = mkSpec (UcContract.uc06Reach, V7Rel.EagerHash, [V7Rel.anyKey kReach], [
        V7Rel.Col.int ("src", #src),
        V7Rel.Col.int ("dst", #dst)
      ], [])
      val bomBase = V7Rel.fromList reachSpec
        (List.map (fn e => {src = #parent e, dst = #child e}) UcData.uc6BomEdges)
      fun fixpoint (reach, delta) =
        let
          val next = V7Rel.equijoinOn {
            leftKey = #dst,
            rightKey = #src,
            dict = _ordHash,
            eqPairs = [("dst", "src")],
            spec = reachSpec,
            merge = fn (l, r) => {src = #src l, dst = #dst r}
          } (delta, bomBase)
          val newDelta = V7Rel.difference (next, reach)
        in
          if V7Rel.isEmpty newDelta then reach
          else fixpoint (V7Rel.union (reach, newDelta), newDelta)
        end
      val reachRel = fixpoint (bomBase, bomBase)
    in
      [
        (UcContract.uc06Triangles, V7Rel.toCanonical {workload = UcContract.uc06Triangles} triRel),
        (UcContract.uc06Cliques4, V7Rel.toCanonical {workload = UcContract.uc06Cliques4} cliq4Rel),
        (UcContract.uc06Diamonds, V7Rel.toCanonical {workload = UcContract.uc06Diamonds} diamRel),
        (UcContract.uc06Reach, V7Rel.toCanonical {workload = UcContract.uc06Reach} reachRel)
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance (IVM)                *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      val kCust = mkKey "custId" ["custId"] #custId
      val custSpec = mkSpec ("uc7_custs", V7Rel.EagerHash, [V7Rel.anyKey kCust], [
        V7Rel.Col.int ("custId", #custId),
        V7Rel.Col.string ("segment", #segment),
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.bool ("active", #active)
      ], [])
      val activeCusts = V7Rel.select #active (V7Rel.fromList custSpec UcData.uc7Customers)

      val kSeg = mkKey "segment" ["segment"] #segment
      val ivmSpec = mkSpec (UcContract.uc07Ivm, V7Rel.EagerHash, [V7Rel.anyKey kSeg], [
        V7Rel.Col.string ("segment", #segment),
        V7Rel.Col.int ("orderCount", #orderCount),
        V7Rel.Col.real ("totalAmount", #totalAmount)
      ], [])

      fun applyDeltaToState (sign : int, ord : UcData.uc7_order, stateRel) =
        if #priority ord > 2 then stateRel
        else
          case V7Rel.lookup kCust (#custId ord) activeCusts of
            [] => stateRel
          | c :: _ =>
              let
                val seg = #segment c
                val dAmt = if sign >= 0 then #amount ord else ~(#amount ord)
                val row = {segment = seg, orderCount = sign, totalAmount = dAmt}
              in
                V7Rel.insertWith (fn (old, d) => {
                  old where
                  orderCount = #orderCount old + #orderCount d,
                  totalAmount = #totalAmount old + #totalAmount d
                }) row stateRel
              end

      val initState =
        List.foldl (fn (ord, st) => applyDeltaToState (1, ord, st))
                   (V7Rel.empty ivmSpec) UcData.uc7Orders

      fun summarizeState stateRel =
        List.foldl (fn (r, (cnt, tot)) => (cnt + #orderCount r, tot + #totalAmount r))
                   (0, 0.0) (V7Rel.toList stateRel)

      val (c0, s0) = summarizeState initState
      val (finalState, histRev) =
        List.foldl (fn (b : UcData.uc7_batch, (st, hAcc)) =>
          let
            val st' =
              List.foldl (fn (d : UcData.uc7_delta, acc) =>
                applyDeltaToState (#sign d, #order d, acc)) st (#orderDeltas b)
            val (cnt, tot) = summarizeState st'
            val hRow = {batchId = #batchId b, rowCount = cnt, totalSum = tot}
          in
            (st', hRow :: hAcc)
          end) (initState, [{batchId = 0, rowCount = c0, totalSum = s0}]) UcData.uc7Batches

      val kHist = mkKey "batchId" ["batchId"] #batchId
      val histSpec = mkSpec (UcContract.uc07History, V7Rel.EagerHash, [V7Rel.anyKey kHist], [
        V7Rel.Col.int ("batchId", #batchId),
        V7Rel.Col.int ("rowCount", #rowCount),
        V7Rel.Col.real ("totalSum", #totalSum)
      ], [])
      val histOrd = V7Rel.orderBy #batchId _ordHash (V7Rel.fromList histSpec (List.rev histRev))
      val histTable = makeOrderedTable (UcContract.uc07History, fn r => [
        ParityHarness.CInt (IntInf.fromInt (#batchId r)),
        ParityHarness.CInt (IntInf.fromInt (#rowCount r)),
        ParityHarness.CReal (#totalSum r)
      ], histOrd)
    in
      [
        (UcContract.uc07Ivm, V7Rel.toCanonical {workload = UcContract.uc07Ivm} finalState),
        (UcContract.uc07History, histTable)
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  fun runUc8 () : (string * ParityHarness.table) list =
    let
      fun ratingCol (name, get) =
        V7Rel.Col.custom {
          name = name,
          ty = "string",
          toCell = fn r => ParityHarness.CStr (UcData.creditRatingToString (get r)),
          toText = fn r => SOME (UcData.creditRatingToString (get r)),
          toReal = NONE,
          toSql = fn r => SqliteValue.Text (UcData.creditRatingToString (get r))
        }
      fun ratCol (name, get) =
        V7Rel.Col.custom {
          name = name,
          ty = "string",
          toCell = fn r => ParityHarness.CStr (Rational.toString (get r)),
          toText = fn r => SOME (Rational.toString (get r)),
          toReal = SOME (fn r => SOME (Rational.toReal (get r))),
          toSql = fn r => SqliteValue.Text (Rational.toString (get r))
        }
      fun ballCol (name, get) =
        V7Rel.Col.custom {
          name = name,
          ty = "real",
          toCell = fn r => ParityHarness.CReal (RealBall.toReal (get r)),
          toText = fn r => SOME (UcData.showRealBall (get r)),
          toReal = SOME (fn r => SOME (RealBall.toReal (get r))),
          toSql = fn r => SqliteValue.Real (RealBall.toReal (get r))
        }
      fun termCol (name, get) =
        V7Rel.Col.custom {
          name = name,
          ty = "string",
          toCell = fn r => ParityHarness.CStr (UcData.showTerm (get r)),
          toText = fn r => SOME (UcData.showTerm (get r)),
          toReal = NONE,
          toSql = fn r => SqliteValue.Text (UcData.showTerm (get r))
        }

      val kInst = mkKey "instId" ["instId"] #instId
      val instSpec = mkSpec ("uc8_inst", V7Rel.EagerHash, [V7Rel.anyKey kInst], [
        V7Rel.Col.int ("instId", #instId),
        ratingCol ("rating", #rating),
        ratCol ("weight", #weight),
        ballCol ("spreadBall", #spreadBall),
        dateCol ("maturity", #maturity),
        termCol ("ruleTerm", #ruleTerm)
      ], [])
      val instRel = V7Rel.fromList instSpec UcData.uc8Instruments

      val kRat = mkKey "rating" ["rating"] #rating
      val metaSpec = mkSpec ("uc8_meta", V7Rel.EagerHash, [V7Rel.anyKey kRat], [
        ratingCol ("rating", #rating),
        ratCol ("maxRiskWeight", #maxRiskWeight),
        V7Rel.Col.bool ("investmentGrade", #investmentGrade)
      ], [])
      val metaRel = V7Rel.fromList metaSpec UcData.uc8RatingMeta

      val thresh = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)
      val filtInst = V7Rel.select (fn r => Rational.> (#weight r, thresh)) instRel

      val kDom = mkKey "instId" ["instId"] #instId
      val domSpec = mkSpec (UcContract.uc08Domains, V7Rel.EagerHash, [V7Rel.anyKey kDom], [
        V7Rel.Col.int ("instId", #instId),
        ratingCol ("rating", #rating),
        ratCol ("weight", #weight),
        ballCol ("spreadBall", #spreadBall),
        dateCol ("maturity", #maturity),
        termCol ("termStr", #ruleTerm),
        V7Rel.Col.bool ("investmentGrade", #investmentGrade)
      ], [])

      val joined = V7Rel.equijoinOn {
        leftKey = #rating,
        rightKey = #rating,
        dict = _ordHash,
        eqPairs = [("rating", "rating")],
        spec = domSpec,
        merge = fn (i, m) => i ++ (m \ {rating})
      } (filtInst, metaRel)

      val ord = V7Rel.orderBy #instId _ordHash joined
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
      val rowSpec = mkSpec ("uc10_rows", V7Rel.EagerHash, [V7Rel.anyKey kRow], [
        V7Rel.Col.string ("zip", #zip),
        V7Rel.Col.string ("city", #city),
        V7Rel.Col.string ("state", #state),
        V7Rel.Col.string ("dept", #dept),
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.real ("salary", #salary),
        V7Rel.Col.string ("course", #course),
        V7Rel.Col.string ("room", #room),
        V7Rel.Col.string ("slot", #slot)
      ], fdsList)
      val validRel = V7Rel.fromList rowSpec UcData.uc10ValidRows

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

      val c5 = not (Option.isSome (V7Rel.verifyFds UcData.uc10GetAttr validRel))
      val c6 = Option.isSome (FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows)

      val kCheck = mkKey "checkName" ["checkName"] #checkName
      val fdSpec = mkSpec (UcContract.uc10Fd, V7Rel.EagerHash, [V7Rel.anyKey kCheck], [
        V7Rel.Col.string ("checkName", #checkName),
        V7Rel.Col.bool ("passed", #passed),
        V7Rel.Col.string ("detail", #detail)
      ], [])
      val fdRel = V7Rel.fromList fdSpec [
        {checkName = "closure_zip", passed = c1, detail = "zip+={zip,city,state}"},
        {checkName = "project_key_synth", passed = c2, detail = "key={zip,dept,empId,course,room}"},
        {checkName = "bcnf_full_false", passed = c3, detail = "full_is_bcnf=false"},
        {checkName = "bcnf_zip_true", passed = c4, detail = "zip_is_bcnf=true"},
        {checkName = "verify_valid_none", passed = c5, detail = "valid_violations=0"},
        {checkName = "verify_violating_some", passed = c6, detail = "violating_detected=true"}
      ]

      (* uc10_bcnf: project uc10ValidRows onto (zip, city, state, dept, empId, salary) *)
      val kBcnf = mkKey "bcnf_key" ["zip", "dept", "empId"] (fn r => (#zip r, #dept r, #empId r))
      val bcnfSpec = mkSpec (UcContract.uc10Bcnf, V7Rel.EagerHash, [V7Rel.anyKey kBcnf], [
        V7Rel.Col.string ("zip", #zip),
        V7Rel.Col.string ("city", #city),
        V7Rel.Col.string ("state", #state),
        V7Rel.Col.string ("dept", #dept),
        V7Rel.Col.int ("empId", #empId),
        V7Rel.Col.real ("salary", #salary)
      ], [])
      val bcnfRel = V7Rel.project {
        keep = ["zip", "city", "state", "dept", "empId", "salary"],
        spec = SOME bcnfSpec,
        proj = fn r => r \ {course, room, slot}
      } validRel
    in
      [
        (UcContract.uc10Fd, V7Rel.toCanonical {workload = UcContract.uc10Fd} fdRel),
        (UcContract.uc10Bcnf, V7Rel.toCanonical {workload = UcContract.uc10Bcnf} bcnfRel)
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & Database-Backed Probe         *)
  (* ================================================================ *)

  fun runUc12 () : (string * ParityHarness.table) list * UcContract.pushdown_telemetry list =
    let
      (* ---- uc12a_roundtrip ---- *)
      val ds20k = UcData.uc12aDataset 20000

      val k12aRow = mkKey "id" ["id"] #id
      val row12aSpec = mkSpec ("uc12a_rows", V7Rel.EagerHash, [V7Rel.anyKey k12aRow], [
        V7Rel.Col.int ("id", #id),
        V7Rel.Col.int ("bucket", #bucket),
        V7Rel.Col.string ("code", #code),
        V7Rel.Col.real ("valReal", #valReal)
      ], [])

      val kBucket = mkKey "bucket" ["bucket"] #bucket
      val grp12aSpec = mkSpec (UcContract.uc12aRoundtrip, V7Rel.EagerHash, [V7Rel.anyKey kBucket], [
        V7Rel.Col.int ("bucket", #bucket),
        V7Rel.Col.int ("rowCount", #rowCount),
        V7Rel.Col.real ("totalVal", #totalVal)
      ], [])

      val uc12aRel = Sqlite.withMemory (fn db =>
        let
          val sqlRows = List.map (fn r : UcData.uc12a_row => [
            SqliteValue.Int (Int64.fromInt (#id r)),
            SqliteValue.Int (Int64.fromInt (#bucket r)),
            SqliteValue.Text (#code r),
            SqliteValue.Real (#valReal r)
          ]) ds20k
          val () = SqliteBridge.writeTable db {
            table = "uc12a",
            columns = [("id", "int"), ("bucket", "int"), ("code", "string"), ("valReal", "real")],
            rows = sqlRows,
            dropIfExists = true
          }
          val () = Sqlite.exec (db, "CREATE INDEX idx_uc12a_id ON uc12a(id)")
          val pageSize = 100
          fun foldPages (lo, acc) =
            if lo > 20000 then acc
            else
              let
                val hi = lo + pageSize - 1
                val chunk = V7Rel.fromSqlite {
                  db = db,
                  sql = "SELECT id, bucket, code, valReal FROM uc12a WHERE id >= ? AND id <= ?",
                  params = [SqliteValue.Int (Int64.fromInt lo), SqliteValue.Int (Int64.fromInt hi)],
                  spec = row12aSpec,
                  parseRow = fn row => {
                    id = Int64.toInt (Sqlite.colInt64 (row, 0)),
                    bucket = Int64.toInt (Sqlite.colInt64 (row, 1)),
                    code = Sqlite.colText (row, 2),
                    valReal = Sqlite.colReal (row, 3)
                  },
                  counter = NONE
                }
                val filt = V7Rel.select (fn r => #id r mod 2 = 0) chunk
                val grp = V7Rel.groupBy {
                  by = #bucket,
                  byAttrs = ["bucket"],
                  aggAttrs = ["rowCount", "totalVal"],
                  dict = _ordHash,
                  spec = grp12aSpec,
                  build = fn (b, rs) => {
                    bucket = b,
                    rowCount = V7Rel.Agg.run V7Rel.Agg.count rs,
                    totalVal = V7Rel.Agg.run (V7Rel.Agg.sumReal #valReal) rs
                  }
                } filt
                val acc' =
                  List.foldl (fn (r, a) =>
                    V7Rel.insertWith (fn (old, d) => {
                      old where
                      rowCount = #rowCount old + #rowCount d,
                      totalVal = #totalVal old + #totalVal d
                    }) r a) acc (V7Rel.toList grp)
              in
                foldPages (hi + 1, acc')
              end
        in
          foldPages (1, V7Rel.empty grp12aSpec)
        end)

      (* ---- uc12b_pushdown & uc12b_hybrid ---- *)
      val db12bPath = "/tmp/rune_uc12b_v7.sqlite"
      val info12b = UcData.buildUc12bDb db12bPath
      val totalDbRows = #nFacts info12b + #nDims info12b

      val kDim = mkKey "dim_id" ["dim_id"] #dim_id
      val dimsSpec = mkSpec ("dims", V7Rel.EagerHash, [V7Rel.anyKey kDim], [
        V7Rel.Col.int ("dim_id", #dim_id),
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.string ("dim_cat", #dim_cat),
        V7Rel.Col.real ("weight", #weight)
      ], [])

      val kFact = mkKey "fact_id" ["fact_id"] #fact_id
      val factsSpec = mkSpec ("facts", V7Rel.EagerHash, [V7Rel.anyKey kFact], [
        V7Rel.Col.int ("fact_id", #fact_id),
        V7Rel.Col.int ("dim_id", #dim_id),
        V7Rel.Col.real ("amount", #amount),
        V7Rel.Col.int ("qty", #qty),
        V7Rel.Col.string ("tag", #tag)
      ], [])

      val kJoined = mkKey "fact_id" ["fact_id"] #fact_id
      val joinedSpec = mkSpec ("facts_dims", V7Rel.EagerHash, [V7Rel.anyKey kJoined], [
        V7Rel.Col.int ("fact_id", #fact_id),
        V7Rel.Col.int ("dim_id", #dim_id),
        V7Rel.Col.real ("amount", #amount),
        V7Rel.Col.int ("qty", #qty),
        V7Rel.Col.string ("tag", #tag),
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.string ("dim_cat", #dim_cat),
        V7Rel.Col.real ("weight", #weight)
      ], [])

      val kReg = mkKey "region" ["region"] #region
      val out12bSpec = mkSpec ("uc12b_out", V7Rel.EagerHash, [V7Rel.anyKey kReg], [
        V7Rel.Col.string ("region", #region),
        V7Rel.Col.int ("n_facts", #n_facts),
        V7Rel.Col.real ("total_amt", #total_amt)
      ], [])

      fun run12bQuery (workloadName, factPred) =
        let
          val cnt = SqliteBridge.newCounter ()
          val ordRes = Sqlite.withDb db12bPath (fn db =>
            let
              val dimsRel = V7Rel.fromSqlite {
                db = db,
                sql = "SELECT dim_id, region, dim_cat, weight FROM dims",
                params = [],
                spec = dimsSpec,
                parseRow = fn row => {
                  dim_id = Int64.toInt (Sqlite.colInt64 (row, 0)),
                  region = Sqlite.colText (row, 1),
                  dim_cat = Sqlite.colText (row, 2),
                  weight = Sqlite.colReal (row, 3)
                },
                counter = SOME cnt
              }
              val hwDims = V7Rel.select (fn d => #dim_cat d = "Hardware") dimsRel
              val pageSize = 100
              val nFacts = #nFacts info12b
              fun foldFacts (lo, acc) =
                if lo > nFacts then acc
                else
                  let
                    val hi = Int.min (nFacts, lo + pageSize - 1)
                    val fChunk = V7Rel.fromSqlite {
                      db = db,
                      sql = "SELECT fact_id, dim_id, amount, qty, tag FROM facts WHERE fact_id >= ? AND fact_id <= ?",
                      params = [SqliteValue.Int (Int64.fromInt lo), SqliteValue.Int (Int64.fromInt hi)],
                      spec = factsSpec,
                      parseRow = fn row => {
                        fact_id = Int64.toInt (Sqlite.colInt64 (row, 0)),
                        dim_id = Int64.toInt (Sqlite.colInt64 (row, 1)),
                        amount = Sqlite.colReal (row, 2),
                        qty = Int64.toInt (Sqlite.colInt64 (row, 3)),
                        tag = Sqlite.colText (row, 4)
                      },
                      counter = SOME cnt
                    }
                    val fFilt = V7Rel.select factPred fChunk
                    val joined = V7Rel.equijoinOn {
                      leftKey = #dim_id,
                      rightKey = #dim_id,
                      dict = _ordHash,
                      eqPairs = [("dim_id", "dim_id")],
                      spec = joinedSpec,
                      merge = fn (f, d) => f ++ (d \ {dim_id})
                    } (fFilt, hwDims)
                    val grp = V7Rel.groupBy {
                      by = #region,
                      byAttrs = ["region"],
                      aggAttrs = ["n_facts", "total_amt"],
                      dict = _ordHash,
                      spec = out12bSpec,
                      build = fn (reg, rs) => {
                        region = reg,
                        n_facts = V7Rel.Agg.run V7Rel.Agg.count rs,
                        total_amt = V7Rel.Agg.run (V7Rel.Agg.sumReal (fn r => #amount r * #weight r)) rs
                      }
                    } joined
                    val acc' =
                      List.foldl (fn (r, a) =>
                        V7Rel.insertWith (fn (old, d) => {
                          old where
                          n_facts = #n_facts old + #n_facts d,
                          total_amt = #total_amt old + #total_amt d
                        }) r a) acc (V7Rel.toList grp)
                  in
                    foldFacts (hi + 1, acc')
                  end
              val aggRel = foldFacts (1, V7Rel.empty out12bSpec)
            in
              V7Rel.head 10 (V7Rel.orderByCmp (fn (a, b) =>
                case #compare OrdHash.realTotal (#total_amt b, #total_amt a) of
                  EQUAL => String.compare (#region a, #region b)
                | ord => ord) aggRel)
            end)
          val tbl = makeOrderedTable (workloadName, fn r => [
            ParityHarness.CStr (#region r),
            ParityHarness.CInt (IntInf.fromInt (#n_facts r)),
            ParityHarness.CReal (#total_amt r)
          ], ordRes)
        in
          (tbl, SqliteBridge.fetchedRows cnt)
        end

      val (pushTbl, pushFetched) =
        run12bQuery (UcContract.uc12bPushdown, fn f => #amount f > 50.0)
      val (hybTbl, hybFetched) =
        run12bQuery (UcContract.uc12bHybrid, fn f =>
          #amount f > 50.0 andalso (#tag f = "A" orelse Real.round (#amount f) mod 3 = 0))
      val () = (OS.FileSys.remove db12bPath handle OS.SysErr _ => ())

      val telems : UcContract.pushdown_telemetry list = [
        {
          variant = variantName,
          workload = UcContract.uc12bPushdown,
          totalDbRows = totalDbRows,
          fetchedRows = pushFetched,
          pushedDown = false,
          notes = "Eager pure-library V7Rel materializes all 100k facts + 500 dims via V7Rel.fromSqlite before filtering/joining in SML"
        },
        {
          variant = variantName,
          workload = UcContract.uc12bHybrid,
          totalDbRows = totalDbRows,
          fetchedRows = hybFetched,
          pushedDown = false,
          notes = "Eager pure-library V7Rel materializes all 100k facts + 500 dims via V7Rel.fromSqlite and applies local SML UDF predicate"
        }
      ]
    in
      (
        [
          (UcContract.uc12aRoundtrip, V7Rel.toCanonical {workload = UcContract.uc12aRoundtrip} uc12aRel),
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
