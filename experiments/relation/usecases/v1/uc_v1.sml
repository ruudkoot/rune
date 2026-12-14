(* UC1..UC8, UC10, UC12a, UC12b workloads implemented over V1 (Parametric Record Relations). *)
structure UcV1 =
struct
  val variantName = "V1"
  val defaultPolicy = V1Rel.EagerAvl

  (* ---- Shared Helpers ---- *)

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

  fun pairStrOrdHash () : (string * string) OrdHash.t =
    OrdHash.pair (OrdHash.string, OrdHash.string)

  fun pairIntOrdHash () : (int * int) OrdHash.t =
    OrdHash.pair (OrdHash.int, OrdHash.int)

  fun pairStrIntOrdHash () : (string * int) OrdHash.t =
    OrdHash.pair (OrdHash.string, OrdHash.int)

  fun pairStrDateOrdHash () : (string * CivilDate.t) OrdHash.t =
    OrdHash.pair (OrdHash.string, OrdHash.civilDate)

  fun realCmp (a : real, b : real) : order =
    #compare OrdHash.realTotal (a, b)

  fun realEq (a : real, b : real) : bool =
    realCmp (a, b) = EQUAL

  fun optRealEq (a : real option, b : real option) : bool =
    OrdHash.equal (OrdHash.option OrdHash.realTotal) (a, b)

  fun optStrEq (a : string option, b : string option) : bool =
    OrdHash.equal (OrdHash.option OrdHash.string) (a, b)

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division                       *)
  (* ================================================================ *)

  fun runUc1 () : ParityHarness.table list =
    let
      val deptKey : (UcData.uc1_dept, int) V1Rel.key =
        V1Rel.uniqueKey {name = "deptId", get = #deptId, ordHash = OrdHash.int}
      val deptRel = V1Rel.fromList (V1Rel.spec {
        name = SOME "depts",
        policy = defaultPolicy,
        keys = [V1Rel.anyKey deptKey],
        rowEqual = SOME (fn (a, b) => #deptId a = #deptId b),
        columns = [
          V1Rel.Col.int ("deptId", #deptId),
          V1Rel.Col.string ("deptName", #deptName),
          V1Rel.Col.real ("budget", #budget)
        ],
        fds = [(["deptId"], ["deptName", "budget"])]
      }) UcData.uc1Depts

      val empKey : (UcData.uc1_emp, int) V1Rel.key =
        V1Rel.uniqueKey {name = "empId", get = #empId, ordHash = OrdHash.int}
      val empDeptKey : (UcData.uc1_emp, int) V1Rel.key =
        V1Rel.secondaryKey {name = "deptId", unique = false, get = #deptId, ordHash = OrdHash.int}
      val empRel = V1Rel.fromList (V1Rel.spec {
        name = SOME "emps",
        policy = defaultPolicy,
        keys = [V1Rel.anyKey empKey, V1Rel.anyKey empDeptKey],
        rowEqual = SOME (fn (a, b) => #empId a = #empId b),
        columns = [
          V1Rel.Col.int ("empId", #empId),
          V1Rel.Col.string ("empName", #empName),
          V1Rel.Col.int ("deptId", #deptId),
          V1Rel.Col.real ("salary", #salary),
          V1Rel.Col.bool ("active", #active)
        ],
        fds = [(["empId"], ["empName", "deptId", "salary", "active"])]
      }) UcData.uc1Emps

      val assignKey : (UcData.uc1_assign, int * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "emp_proj",
          get = fn a => (#empId a, #projId a),
          ordHash = pairIntOrdHash ()
        }
      val assignEmpKey : (UcData.uc1_assign, int) V1Rel.key =
        V1Rel.secondaryKey {name = "empId", unique = false, get = #empId, ordHash = OrdHash.int}
      val assignRel = V1Rel.fromList (V1Rel.spec {
        name = SOME "assignments",
        policy = defaultPolicy,
        keys = [V1Rel.anyKey assignKey, V1Rel.anyKey assignEmpKey],
        rowEqual = SOME (fn (a, b) => #empId a = #empId b andalso #projId a = #projId b),
        columns = [
          V1Rel.Col.int ("empId", #empId),
          V1Rel.Col.int ("projId", #projId),
          V1Rel.Col.int ("hours", #hours)
        ],
        fds = [(["empId", "projId"], ["hours"])]
      }) UcData.uc1Assignments

      val engProjKey : (UcData.uc1_proj_key, int) V1Rel.key =
        V1Rel.uniqueKey {name = "projId", get = #projId, ordHash = OrdHash.int}
      val engProjRel = V1Rel.fromList (V1Rel.spec {
        name = SOME "engProjects",
        policy = defaultPolicy,
        keys = [V1Rel.anyKey engProjKey],
        rowEqual = SOME (fn (a, b) => #projId a = #projId b),
        columns = [V1Rel.Col.int ("projId", #projId)],
        fds = []
      }) UcData.uc1EngProjects

      (* uc01_ra *)
      type emp_dept = {
        empId : int, empName : string, deptName : string, salary : real, budget : real
      }
      val edKey : (emp_dept, int) V1Rel.key =
        V1Rel.uniqueKey {name = "empId", get = #empId, ordHash = OrdHash.int}
      val edSpec = V1Rel.simpleSpec {
        policy = defaultPolicy,
        primary = V1Rel.anyKey edKey,
        rowEqual = SOME (fn (a, b) => #empId a = #empId b)
      }
      type ra_row = {empId : int, empName : string, deptName : string, totalComp : real}
      val raKey : (ra_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "empId", get = #empId, ordHash = OrdHash.int}
      val raSpec = V1Rel.spec {
        name = SOME UcContract.uc01Ra,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey raKey],
        rowEqual = SOME (fn (a, b) => #empId a = #empId b andalso realEq (#totalComp a, #totalComp b)),
        columns = [
          V1Rel.Col.int ("empId", #empId),
          V1Rel.Col.string ("empName", #empName),
          V1Rel.Col.string ("deptName", #deptName),
          V1Rel.Col.real ("totalComp", #totalComp)
        ],
        fds = [(["empId"], ["empName", "deptName", "totalComp"])]
      }
      val activeEmps = V1Rel.select #active empRel
      val joinedEd = V1Rel.naturalJoin {
        leftKey = empDeptKey,
        rightKey = deptKey,
        spec = edSpec,
        combine = fn (e, d) => {
          empId = #empId e,
          empName = #empName e,
          deptName = #deptName d,
          salary = #salary e,
          budget = #budget d
        }
      } (activeEmps, deptRel)
      val raRel = V1Rel.extend {
        spec = raSpec,
        map = fn r => {
          empId = #empId r,
          empName = #empName r,
          deptName = #deptName r,
          totalComp = #salary r + 0.01 * #budget r
        }
      } joinedEd

      (* uc01_semijoin & uc01_antijoin *)
      type emp_name = {empId : int, empName : string}
      val enKey : (emp_name, int) V1Rel.key =
        V1Rel.uniqueKey {name = "empId", get = #empId, ordHash = OrdHash.int}
      val enSpec = V1Rel.spec {
        name = SOME "emp_name",
        policy = defaultPolicy,
        keys = [V1Rel.anyKey enKey],
        rowEqual = SOME (fn (a, b) => #empId a = #empId b andalso #empName a = #empName b),
        columns = [
          V1Rel.Col.int ("empId", #empId),
          V1Rel.Col.string ("empName", #empName)
        ],
        fds = [(["empId"], ["empName"])]
      }
      val semiRel = V1Rel.project {
        spec = enSpec,
        map = fn e => {empId = #empId e, empName = #empName e}
      } (V1Rel.semijoin {leftKey = empKey, rightKey = assignEmpKey} (empRel, assignRel))
      val antiRel = V1Rel.project {
        spec = enSpec,
        map = fn e => {empId = #empId e, empName = #empName e}
      } (V1Rel.antijoin {leftKey = empKey, rightKey = assignEmpKey} (empRel, assignRel))

      (* uc01_setops *)
      val skillKey : (UcData.uc1_skill, int * string) V1Rel.key =
        V1Rel.uniqueKey {
          name = "emp_tag",
          get = fn s => (#empId s, #tag s),
          ordHash = OrdHash.pair (OrdHash.int, OrdHash.string)
        }
      val skillSpec = V1Rel.spec {
        name = SOME UcContract.uc01SetOps,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey skillKey],
        rowEqual = SOME (fn (a, b) => #empId a = #empId b andalso #tag a = #tag b),
        columns = [
          V1Rel.Col.int ("empId", #empId),
          V1Rel.Col.string ("tag", #tag)
        ],
        fds = []
      }
      val skillA = V1Rel.fromList skillSpec UcData.uc1SkillTeamA
      val skillB = V1Rel.fromList skillSpec UcData.uc1SkillTeamB
      val setOpsRel = V1Rel.difference (V1Rel.union (skillA, skillB), V1Rel.intersect (skillA, skillB))

      (* uc01_divide *)
      type ep_pair = {empId : int, projId : int}
      val epKey : (ep_pair, int * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "ep",
          get = fn r => (#empId r, #projId r),
          ordHash = pairIntOrdHash ()
        }
      val epEmpKey : (ep_pair, int) V1Rel.key =
        V1Rel.secondaryKey {name = "empId", unique = false, get = #empId, ordHash = OrdHash.int}
      val epProjKey : (ep_pair, int) V1Rel.key =
        V1Rel.secondaryKey {name = "projId", unique = false, get = #projId, ordHash = OrdHash.int}
      val epSpec = V1Rel.spec {
        name = SOME "ep",
        policy = defaultPolicy,
        keys = [V1Rel.anyKey epKey, V1Rel.anyKey epEmpKey, V1Rel.anyKey epProjKey],
        rowEqual = SOME (fn (a, b) => #empId a = #empId b andalso #projId a = #projId b),
        columns = [V1Rel.Col.int ("empId", #empId), V1Rel.Col.int ("projId", #projId)],
        fds = []
      }
      type q_id = {empId : int}
      val qKey : (q_id, int) V1Rel.key =
        V1Rel.uniqueKey {name = "empId", get = #empId, ordHash = OrdHash.int}
      val qSpec = V1Rel.simpleSpec {
        policy = defaultPolicy,
        primary = V1Rel.anyKey qKey,
        rowEqual = SOME (fn (a, b) => #empId a = #empId b)
      }
      val epRel = V1Rel.project {
        spec = epSpec,
        map = fn a => {empId = #empId a, projId = #projId a}
      } assignRel
      val qRel = V1Rel.divide {
        divisorKey = engProjKey,
        dividendDivisorKey = epProjKey,
        quotientKey = epEmpKey,
        quotientOrdHash = OrdHash.int,
        spec = qSpec,
        makeRow = fn eid => {empId = eid}
      } (epRel, engProjRel)
      val divRel = V1Rel.equijoin {
        leftKey = qKey,
        rightKey = empKey,
        spec = enSpec,
        combine = fn (_, e) => {empId = #empId e, empName = #empName e}
      } (qRel, empRel)
    in
      [
        V1Rel.toCanonical {workload = UcContract.uc01Ra} raRel,
        V1Rel.toCanonical {workload = UcContract.uc01Semijoin} semiRel,
        V1Rel.toCanonical {workload = UcContract.uc01Antijoin} antiRel,
        V1Rel.toCanonical {workload = UcContract.uc01SetOps} setOpsRel,
        V1Rel.toCanonical {workload = UcContract.uc01Divide} divRel
      ]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  fun runUc2 () : ParityHarness.table list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams
      val pol = V1Rel.LazyMemo

      val regKey : (UcData.tpch_region, int) V1Rel.key =
        V1Rel.uniqueKey {name = "r_regionkey", get = #r_regionkey, ordHash = OrdHash.int}
      val regRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = pol, primary = V1Rel.anyKey regKey,
        rowEqual = SOME (fn (a, b) => #r_regionkey a = #r_regionkey b)
      }) (#regions d)

      val natKey : (UcData.tpch_nation, int) V1Rel.key =
        V1Rel.uniqueKey {name = "n_nationkey", get = #n_nationkey, ordHash = OrdHash.int}
      val natRegKey : (UcData.tpch_nation, int) V1Rel.key =
        V1Rel.secondaryKey {name = "n_regionkey", unique = false, get = #n_regionkey, ordHash = OrdHash.int}
      val natRel = V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey natKey, V1Rel.anyKey natRegKey],
        rowEqual = SOME (fn (a, b) => #n_nationkey a = #n_nationkey b),
        columns = [], fds = []
      }) (#nations d)

      val supKey : (UcData.tpch_supplier, int) V1Rel.key =
        V1Rel.uniqueKey {name = "s_suppkey", get = #s_suppkey, ordHash = OrdHash.int}
      val supNatKey : (UcData.tpch_supplier, int) V1Rel.key =
        V1Rel.secondaryKey {name = "s_nationkey", unique = false, get = #s_nationkey, ordHash = OrdHash.int}
      val supKeyNatKey : (UcData.tpch_supplier, int * int) V1Rel.key =
        V1Rel.secondaryKey {
          name = "s_suppkey_nation",
          unique = false,
          get = fn s => (#s_suppkey s, #s_nationkey s),
          ordHash = pairIntOrdHash ()
        }
      val supRel = V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey supKey, V1Rel.anyKey supNatKey, V1Rel.anyKey supKeyNatKey],
        rowEqual = SOME (fn (a, b) => #s_suppkey a = #s_suppkey b),
        columns = [], fds = []
      }) (#suppliers d)

      val custKey : (UcData.tpch_customer, int) V1Rel.key =
        V1Rel.uniqueKey {name = "c_custkey", get = #c_custkey, ordHash = OrdHash.int}
      val custNatKey : (UcData.tpch_customer, int) V1Rel.key =
        V1Rel.secondaryKey {name = "c_nationkey", unique = false, get = #c_nationkey, ordHash = OrdHash.int}
      val custRel = V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey custKey, V1Rel.anyKey custNatKey],
        rowEqual = SOME (fn (a, b) => #c_custkey a = #c_custkey b),
        columns = [], fds = []
      }) (#customers d)

      val partKey : (UcData.tpch_part, int) V1Rel.key =
        V1Rel.uniqueKey {name = "p_partkey", get = #p_partkey, ordHash = OrdHash.int}
      val partRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = pol, primary = V1Rel.anyKey partKey,
        rowEqual = SOME (fn (a, b) => #p_partkey a = #p_partkey b)
      }) (#parts d)

      val psKey : (UcData.tpch_partsupp, int * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "ps_key",
          get = fn ps => (#ps_partkey ps, #ps_suppkey ps),
          ordHash = pairIntOrdHash ()
        }
      val psPartKey : (UcData.tpch_partsupp, int) V1Rel.key =
        V1Rel.secondaryKey {name = "ps_partkey", unique = false, get = #ps_partkey, ordHash = OrdHash.int}
      val psRel = V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey psKey, V1Rel.anyKey psPartKey],
        rowEqual = SOME (fn (a, b) => #ps_partkey a = #ps_partkey b andalso #ps_suppkey a = #ps_suppkey b),
        columns = [], fds = []
      }) (#partsupps d)

      val ordKey : (UcData.tpch_order, int) V1Rel.key =
        V1Rel.uniqueKey {name = "o_orderkey", get = #o_orderkey, ordHash = OrdHash.int}
      val ordCustKey : (UcData.tpch_order, int) V1Rel.key =
        V1Rel.secondaryKey {name = "o_custkey", unique = false, get = #o_custkey, ordHash = OrdHash.int}
      val ordRel = V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey ordKey, V1Rel.anyKey ordCustKey],
        rowEqual = SOME (fn (a, b) => #o_orderkey a = #o_orderkey b),
        columns = [], fds = []
      }) (#orders d)

      val liKey : (UcData.tpch_lineitem, int * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "l_pk",
          get = fn l => (#l_orderkey l, #l_linenumber l),
          ordHash = pairIntOrdHash ()
        }
      val liOrdKey : (UcData.tpch_lineitem, int) V1Rel.key =
        V1Rel.secondaryKey {name = "l_orderkey", unique = false, get = #l_orderkey, ordHash = OrdHash.int}
      val liSuppKey : (UcData.tpch_lineitem, int) V1Rel.key =
        V1Rel.secondaryKey {name = "l_suppkey", unique = false, get = #l_suppkey, ordHash = OrdHash.int}
      val liRel = V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey liKey, V1Rel.anyKey liOrdKey, V1Rel.anyKey liSuppKey],
        rowEqual = SOME (fn (a, b) => #l_orderkey a = #l_orderkey b andalso #l_linenumber a = #l_linenumber b),
        columns = [], fds = []
      }) (#lineitems d)

      (* ---- Q1 ---- *)
      type q1_row = {
        l_returnflag : string, l_linestatus : string,
        sum_qty : real, sum_base_price : real, sum_disc_price : real, sum_charge : real,
        avg_qty : real, avg_price : real, avg_disc : real, count_order : int
      }
      val q1Key : (q1_row, string * string) V1Rel.key =
        V1Rel.uniqueKey {
          name = "rf_ls",
          get = fn r => (#l_returnflag r, #l_linestatus r),
          ordHash = pairStrOrdHash ()
        }
      val q1Cols = [
        V1Rel.Col.string ("l_returnflag", #l_returnflag),
        V1Rel.Col.string ("l_linestatus", #l_linestatus),
        V1Rel.Col.real ("sum_qty", #sum_qty),
        V1Rel.Col.real ("sum_base_price", #sum_base_price),
        V1Rel.Col.real ("sum_disc_price", #sum_disc_price),
        V1Rel.Col.real ("sum_charge", #sum_charge),
        V1Rel.Col.real ("avg_qty", #avg_qty),
        V1Rel.Col.real ("avg_price", #avg_price),
        V1Rel.Col.real ("avg_disc", #avg_disc),
        V1Rel.Col.int ("count_order", #count_order)
      ]
      val q1Spec = V1Rel.spec {
        name = SOME UcContract.uc02Q1,
        policy = pol,
        keys = [V1Rel.anyKey q1Key],
        rowEqual = NONE,
        columns = q1Cols,
        fds = []
      }
      val liQ1 = V1Rel.select (fn l => CivilDate.compare (#l_shipdate l, #q1MaxShipDate p) <> GREATER) liRel
      val q1Grouped = V1Rel.groupBy {
        get = fn l => (#l_returnflag l, #l_linestatus l),
        ordHash = pairStrOrdHash (),
        spec = q1Spec,
        build = fn ((rf, ls), rs) => {
          l_returnflag = rf,
          l_linestatus = ls,
          sum_qty = V1Rel.Agg.run (V1Rel.Agg.sumReal #l_quantity) rs,
          sum_base_price = V1Rel.Agg.run (V1Rel.Agg.sumReal #l_extendedprice) rs,
          sum_disc_price = V1Rel.Agg.run (V1Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs,
          sum_charge = V1Rel.Agg.run (V1Rel.Agg.sumReal (fn r =>
            #l_extendedprice r * (1.0 - #l_discount r) * (1.0 + #l_tax r))) rs,
          avg_qty = V1Rel.Agg.run (V1Rel.Agg.mean #l_quantity) rs,
          avg_price = V1Rel.Agg.run (V1Rel.Agg.mean #l_extendedprice) rs,
          avg_disc = V1Rel.Agg.run (V1Rel.Agg.mean #l_discount) rs,
          count_order = V1Rel.Agg.run V1Rel.Agg.count rs
        }
      } liQ1
      val q1Ord = V1Window.orderBy (fn (a, b) =>
        case String.compare (#l_returnflag a, #l_returnflag b) of
          EQUAL => String.compare (#l_linestatus a, #l_linestatus b)
        | ord => ord) q1Grouped

      (* ---- Q3 ---- *)
      type q3_co = {o_orderkey : int, o_orderdate : CivilDate.t, o_shippriority : int}
      val q3CoKey : (q3_co, int) V1Rel.key =
        V1Rel.uniqueKey {name = "o_orderkey", get = #o_orderkey, ordHash = OrdHash.int}
      val q3CoSpec = V1Rel.simpleSpec {
        policy = pol, primary = V1Rel.anyKey q3CoKey, rowEqual = NONE
      }
      type q3_col = {
        l_orderkey : int, l_linenumber : int, o_orderdate : CivilDate.t, o_shippriority : int,
        l_extendedprice : real, l_discount : real
      }
      val q3ColKey : (q3_col, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "l_pk", get = fn r => (#l_orderkey r, #l_linenumber r), ordHash = pairIntOrdHash ()}
      val q3ColSpec = V1Rel.simpleSpec {
        policy = pol, primary = V1Rel.anyKey q3ColKey, rowEqual = NONE
      }
      type q3_out = {l_orderkey : int, revenue : real, o_orderdate : CivilDate.t, o_shippriority : int}
      val q3OutKey : (q3_out, int * CivilDate.t * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "q3_grp",
          get = fn r => (#l_orderkey r, #o_orderdate r, #o_shippriority r),
          ordHash = OrdHash.triple (OrdHash.int, OrdHash.civilDate, OrdHash.int)
        }
      val q3Cols = [
        V1Rel.Col.int ("l_orderkey", #l_orderkey),
        V1Rel.Col.real ("revenue", #revenue),
        V1Rel.Col.date ("o_orderdate", #o_orderdate),
        V1Rel.Col.int ("o_shippriority", #o_shippriority)
      ]
      val q3OutSpec = V1Rel.spec {
        name = SOME UcContract.uc02Q3,
        policy = pol,
        keys = [V1Rel.anyKey q3OutKey],
        rowEqual = NONE,
        columns = q3Cols,
        fds = []
      }
      val q3Custs = V1Rel.select (fn c => #c_mktsegment c = #q3Segment p) custRel
      val q3Ords = V1Rel.select (fn o1 => CivilDate.compare (#o_orderdate o1, #q3Date p) = LESS) ordRel
      val q3Lis = V1Rel.select (fn l => CivilDate.compare (#l_shipdate l, #q3Date p) = GREATER) liRel
      val q3Co = V1Rel.equijoin {
        leftKey = custKey,
        rightKey = ordCustKey,
        spec = q3CoSpec,
        combine = fn (_, o1) => {
          o_orderkey = #o_orderkey o1,
          o_orderdate = #o_orderdate o1,
          o_shippriority = #o_shippriority o1
        }
      } (q3Custs, q3Ords)
      val q3Col = V1Rel.equijoin {
        leftKey = q3CoKey,
        rightKey = liOrdKey,
        spec = q3ColSpec,
        combine = fn (co, l) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          o_orderdate = #o_orderdate co,
          o_shippriority = #o_shippriority co,
          l_extendedprice = #l_extendedprice l,
          l_discount = #l_discount l
        }
      } (q3Co, q3Lis)
      val q3Grouped = V1Rel.groupBy {
        get = fn r => (#l_orderkey r, #o_orderdate r, #o_shippriority r),
        ordHash = OrdHash.triple (OrdHash.int, OrdHash.civilDate, OrdHash.int),
        spec = q3OutSpec,
        build = fn ((ok, od, sp), rs) => {
          l_orderkey = ok,
          revenue = V1Rel.Agg.run (V1Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs,
          o_orderdate = od,
          o_shippriority = sp
        }
      } q3Col
      val q3Ord = V1Window.head 10 (V1Window.orderBy (fn (a, b) =>
        case realCmp (#revenue b, #revenue a) of
          EQUAL =>
            (case CivilDate.compare (#o_orderdate a, #o_orderdate b) of
               EQUAL => Int.compare (#l_orderkey a, #l_orderkey b)
             | ord => ord)
        | ord => ord) q3Grouped)

      (* ---- Q5 ---- *)
      type q5_nc = {c_custkey : int, n_nationkey : int, n_name : string}
      val q5NcKey : (q5_nc, int) V1Rel.key =
        V1Rel.uniqueKey {name = "c_custkey", get = #c_custkey, ordHash = OrdHash.int}
      val q5NcSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey q5NcKey, rowEqual = NONE}

      type q5_oc = {o_orderkey : int, n_nationkey : int, n_name : string}
      val q5OcKey : (q5_oc, int) V1Rel.key =
        V1Rel.uniqueKey {name = "o_orderkey", get = #o_orderkey, ordHash = OrdHash.int}
      val q5OcSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey q5OcKey, rowEqual = NONE}

      type q5_loc = {
        l_orderkey : int, l_linenumber : int,
        l_suppkey : int, n_nationkey : int, n_name : string,
        l_extendedprice : real, l_discount : real
      }
      val q5LocKey : (q5_loc, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "l_pk", get = fn r => (#l_orderkey r, #l_linenumber r), ordHash = pairIntOrdHash ()}
      val q5LocSuppNatKey : (q5_loc, int * int) V1Rel.key =
        V1Rel.secondaryKey {
          name = "supp_nat", unique = false,
          get = fn r => (#l_suppkey r, #n_nationkey r),
          ordHash = pairIntOrdHash ()
        }
      val q5LocSpec = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey q5LocKey, V1Rel.anyKey q5LocSuppNatKey],
        rowEqual = NONE, columns = [], fds = []
      }

      type q5_out = {n_name : string, revenue : real}
      val q5OutKey : (q5_out, string) V1Rel.key =
        V1Rel.uniqueKey {name = "n_name", get = #n_name, ordHash = OrdHash.string}
      val q5Cols = [
        V1Rel.Col.string ("n_name", #n_name),
        V1Rel.Col.real ("revenue", #revenue)
      ]
      val q5OutSpec = V1Rel.spec {
        name = SOME UcContract.uc02Q5,
        policy = pol,
        keys = [V1Rel.anyKey q5OutKey],
        rowEqual = NONE,
        columns = q5Cols,
        fds = []
      }

      val q5Reg = V1Rel.select (fn r => #r_name r = #q5Region p) regRel
      val q5Nat = V1Rel.equijoin {
        leftKey = regKey, rightKey = natRegKey,
        spec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey natKey, rowEqual = NONE},
        combine = fn (_, n) => n
      } (q5Reg, natRel)
      val q5Nc = V1Rel.equijoin {
        leftKey = natKey, rightKey = custNatKey,
        spec = q5NcSpec,
        combine = fn (n, c) => {c_custkey = #c_custkey c, n_nationkey = #n_nationkey n, n_name = #n_name n}
      } (q5Nat, custRel)
      val q5Ord = V1Rel.select (fn o1 =>
        CivilDate.compare (#o_orderdate o1, #q5StartDate p) <> LESS andalso
        CivilDate.compare (#o_orderdate o1, #q5EndDate p) = LESS) ordRel
      val q5Oc = V1Rel.equijoin {
        leftKey = q5NcKey, rightKey = ordCustKey,
        spec = q5OcSpec,
        combine = fn (nc, o1) => {o_orderkey = #o_orderkey o1, n_nationkey = #n_nationkey nc, n_name = #n_name nc}
      } (q5Nc, q5Ord)
      val q5Loc = V1Rel.equijoin {
        leftKey = q5OcKey, rightKey = liOrdKey,
        spec = q5LocSpec,
        combine = fn (oc, l) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          l_suppkey = #l_suppkey l,
          n_nationkey = #n_nationkey oc,
          n_name = #n_name oc,
          l_extendedprice = #l_extendedprice l,
          l_discount = #l_discount l
        }
      } (q5Oc, liRel)
      val q5Joined = V1Rel.equijoin {
        leftKey = q5LocSuppNatKey, rightKey = supKeyNatKey,
        spec = q5LocSpec,
        combine = fn (loc, _) => loc
      } (q5Loc, supRel)
      val q5Grouped = V1Rel.groupBy {
        get = #n_name,
        ordHash = OrdHash.string,
        spec = q5OutSpec,
        build = fn (nm, rs) => {
          n_name = nm,
          revenue = V1Rel.Agg.run (V1Rel.Agg.sumReal (fn r => #l_extendedprice r * (1.0 - #l_discount r))) rs
        }
      } q5Joined
      val q5OrdOut = V1Window.orderBy (fn (a, b) =>
        case realCmp (#revenue b, #revenue a) of
          EQUAL => String.compare (#n_name a, #n_name b)
        | ord => ord) q5Grouped

      (* ---- Q9 ---- *)
      type q9_ps = {ps_partkey : int, ps_suppkey : int, ps_supplycost : real}
      val q9PsKey : (q9_ps, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "ps", get = fn r => (#ps_partkey r, #ps_suppkey r), ordHash = pairIntOrdHash ()}
      val q9PsSuppKey : (q9_ps, int) V1Rel.key =
        V1Rel.secondaryKey {name = "s", unique = false, get = #ps_suppkey, ordHash = OrdHash.int}
      val q9PsSpec = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey q9PsKey, V1Rel.anyKey q9PsSuppKey],
        rowEqual = NONE, columns = [], fds = []
      }

      type q9_psn = {ps_partkey : int, ps_suppkey : int, ps_supplycost : real, n_name : string}
      val q9PsnKey : (q9_psn, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "ps", get = fn r => (#ps_partkey r, #ps_suppkey r), ordHash = pairIntOrdHash ()}
      val q9PsnSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey q9PsnKey, rowEqual = NONE}

      type q9_lpsn = {
        l_orderkey : int, l_linenumber : int,
        n_name : string, amount : real
      }
      val q9LpsnKey : (q9_lpsn, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "l_pk", get = fn r => (#l_orderkey r, #l_linenumber r), ordHash = pairIntOrdHash ()}
      val q9LpsnOrdKey : (q9_lpsn, int) V1Rel.key =
        V1Rel.secondaryKey {name = "o", unique = false, get = #l_orderkey, ordHash = OrdHash.int}
      val q9LpsnSpec = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey q9LpsnKey, V1Rel.anyKey q9LpsnOrdKey],
        rowEqual = NONE, columns = [], fds = []
      }

      type q9_full = {
        l_orderkey : int, l_linenumber : int,
        nation : string, o_year : int, amount : real
      }
      val q9FullKey : (q9_full, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "l_pk", get = fn r => (#l_orderkey r, #l_linenumber r), ordHash = pairIntOrdHash ()}
      val q9FullSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey q9FullKey, rowEqual = NONE}

      type q9_out = {nation : string, o_year : int, sum_profit : real}
      val q9OutKey : (q9_out, string * int) V1Rel.key =
        V1Rel.uniqueKey {name = "n_y", get = fn r => (#nation r, #o_year r), ordHash = pairStrIntOrdHash ()}
      val q9Cols = [
        V1Rel.Col.string ("nation", #nation),
        V1Rel.Col.int ("o_year", #o_year),
        V1Rel.Col.real ("sum_profit", #sum_profit)
      ]
      val q9OutSpec = V1Rel.spec {
        name = SOME UcContract.uc02Q9,
        policy = pol,
        keys = [V1Rel.anyKey q9OutKey],
        rowEqual = NONE,
        columns = q9Cols,
        fds = []
      }

      val q9Parts = V1Rel.select (fn pt => containsSubstr (#q9PartSubstr p, #p_name pt)) partRel
      val q9PartSupps = V1Rel.equijoin {
        leftKey = partKey, rightKey = psPartKey,
        spec = q9PsSpec,
        combine = fn (_, ps) => {
          ps_partkey = #ps_partkey ps,
          ps_suppkey = #ps_suppkey ps,
          ps_supplycost = #ps_supplycost ps
        }
      } (q9Parts, psRel)
      type q9_sn = {s_suppkey : int, n_name : string}
      val q9SnKey : (q9_sn, int) V1Rel.key =
        V1Rel.uniqueKey {name = "s", get = #s_suppkey, ordHash = OrdHash.int}
      val q9SnSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey q9SnKey, rowEqual = NONE}
      val q9Sn = V1Rel.equijoin {
        leftKey = supNatKey, rightKey = natKey,
        spec = q9SnSpec,
        combine = fn (s, n) => {s_suppkey = #s_suppkey s, n_name = #n_name n}
      } (supRel, natRel)
      val q9Psn = V1Rel.equijoin {
        leftKey = q9PsSuppKey, rightKey = q9SnKey,
        spec = q9PsnSpec,
        combine = fn (ps, sn) => {
          ps_partkey = #ps_partkey ps,
          ps_suppkey = #ps_suppkey ps,
          ps_supplycost = #ps_supplycost ps,
          n_name = #n_name sn
        }
      } (q9PartSupps, q9Sn)
      val liPartSuppKey : (UcData.tpch_lineitem, int * int) V1Rel.key =
        V1Rel.secondaryKey {
          name = "l_ps", unique = false,
          get = fn l => (#l_partkey l, #l_suppkey l),
          ordHash = pairIntOrdHash ()
        }
      val liRelQ9 = V1Rel.withSpec (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey liKey, V1Rel.anyKey liPartSuppKey],
        rowEqual = NONE, columns = [], fds = []
      }) liRel
      val q9Lpsn = V1Rel.equijoin {
        leftKey = q9PsnKey, rightKey = liPartSuppKey,
        spec = q9LpsnSpec,
        combine = fn (psn, l) => {
          l_orderkey = #l_orderkey l,
          l_linenumber = #l_linenumber l,
          n_name = #n_name psn,
          amount = #l_extendedprice l * (1.0 - #l_discount l) - #ps_supplycost psn * #l_quantity l
        }
      } (q9Psn, liRelQ9)
      val q9Full = V1Rel.equijoin {
        leftKey = q9LpsnOrdKey, rightKey = ordKey,
        spec = q9FullSpec,
        combine = fn (lpsn, o1) => {
          l_orderkey = #l_orderkey lpsn,
          l_linenumber = #l_linenumber lpsn,
          nation = #n_name lpsn,
          o_year = #year (CivilDate.toYmd (#o_orderdate o1)),
          amount = #amount lpsn
        }
      } (q9Lpsn, ordRel)
      val q9Grouped = V1Rel.groupBy {
        get = fn r => (#nation r, #o_year r),
        ordHash = pairStrIntOrdHash (),
        spec = q9OutSpec,
        build = fn ((nat, yr), rs) => {
          nation = nat,
          o_year = yr,
          sum_profit = V1Rel.Agg.run (V1Rel.Agg.sumReal #amount) rs
        }
      } q9Full
      val q9OrdOut = V1Window.orderBy (fn (a, b) =>
        case String.compare (#nation a, #nation b) of
          EQUAL => Int.compare (#o_year b, #o_year a)
        | ord => ord) q9Grouped

      (* ---- Q21 ---- *)
      type q21_ord_flag = {o_orderkey : int, hasMulti : bool}
      val q21FlagKey : (q21_ord_flag, int) V1Rel.key =
        V1Rel.uniqueKey {name = "o_orderkey", get = #o_orderkey, ordHash = OrdHash.int}
      val q21FlagSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey q21FlagKey, rowEqual = NONE}

      fun hasMultipleSuppliers (rs : UcData.tpch_lineitem list) : bool =
        case rs of
          [] => false
        | r0 :: rest =>
            let val s0 = #l_suppkey r0
            in List.exists (fn r => #l_suppkey r <> s0) rest end

      val lateLi = V1Rel.select (fn l =>
        CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) liRel

      val multiSuppOrders = V1Rel.select #hasMulti (V1Rel.groupByKey {
        key = liOrdKey,
        spec = q21FlagSpec,
        build = fn (ok, rs) => {o_orderkey = ok, hasMulti = hasMultipleSuppliers rs}
      } liRel)

      val multiLateOrders = V1Rel.select #hasMulti (V1Rel.groupByKey {
        key = liOrdKey,
        spec = q21FlagSpec,
        build = fn (ok, rs) => {o_orderkey = ok, hasMulti = hasMultipleSuppliers rs}
      } lateLi)

      val saudiNat = V1Rel.select (fn n => #n_name n = #q21Nation p) natRel
      val saudiSups = V1Rel.equijoin {
        leftKey = natKey, rightKey = supNatKey,
        spec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey supKey, rowEqual = NONE},
        combine = fn (_, s) => s
      } (saudiNat, supRel)

      val ordF = V1Rel.select (fn o1 => #o_orderstatus o1 = "F") ordRel

      type q21_cand = {l_orderkey : int, l_linenumber : int, s_name : string}
      val q21CandKey : (q21_cand, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "l_pk", get = fn r => (#l_orderkey r, #l_linenumber r), ordHash = pairIntOrdHash ()}
      val q21CandOrdKey : (q21_cand, int) V1Rel.key =
        V1Rel.secondaryKey {name = "l_orderkey", unique = false, get = #l_orderkey, ordHash = OrdHash.int}
      val q21CandSpec = V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey q21CandKey, V1Rel.anyKey q21CandOrdKey],
        rowEqual = NONE, columns = [], fds = []
      }

      val lateWithSup = V1Rel.equijoin {
        leftKey = supKey, rightKey = liSuppKey,
        spec = q21CandSpec,
        combine = fn (s, l) => {l_orderkey = #l_orderkey l, l_linenumber = #l_linenumber l, s_name = #s_name s}
      } (saudiSups, lateLi)

      val lateOrdF = V1Rel.equijoin {
        leftKey = q21CandOrdKey, rightKey = ordKey,
        spec = q21CandSpec,
        combine = fn (c, _) => c
      } (lateWithSup, ordF)

      val q21Filtered =
        V1Rel.antijoin {leftKey = q21CandOrdKey, rightKey = q21FlagKey}
          (V1Rel.semijoin {leftKey = q21CandOrdKey, rightKey = q21FlagKey} (lateOrdF, multiSuppOrders),
           multiLateOrders)

      type q21_out = {s_name : string, numwait : int}
      val q21OutKey : (q21_out, string) V1Rel.key =
        V1Rel.uniqueKey {name = "s_name", get = #s_name, ordHash = OrdHash.string}
      val q21Cols = [
        V1Rel.Col.string ("s_name", #s_name),
        V1Rel.Col.int ("numwait", #numwait)
      ]
      val q21OutSpec = V1Rel.spec {
        name = SOME UcContract.uc02Q21,
        policy = pol,
        keys = [V1Rel.anyKey q21OutKey],
        rowEqual = NONE,
        columns = q21Cols,
        fds = []
      }
      val q21Grouped = V1Rel.groupBy {
        get = #s_name,
        ordHash = OrdHash.string,
        spec = q21OutSpec,
        build = fn (sn, rs) => {s_name = sn, numwait = V1Rel.Agg.run V1Rel.Agg.count rs}
      } q21Filtered
      val q21OrdOut = V1Window.head 100 (V1Window.orderBy (fn (a, b) =>
        case Int.compare (#numwait b, #numwait a) of
          EQUAL => String.compare (#s_name a, #s_name b)
        | ord => ord) q21Grouped)
    in
      [
        V1Window.toCanonical {workload = UcContract.uc02Q1} q1Ord,
        V1Window.toCanonical {workload = UcContract.uc02Q3} q3Ord,
        V1Window.toCanonical {workload = UcContract.uc02Q5} q5OrdOut,
        V1Window.toCanonical {workload = UcContract.uc02Q9} q9OrdOut,
        V1Window.toCanonical {workload = UcContract.uc02Q21} q21OrdOut
      ]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  fun runUc3 () : ParityHarness.table list =
    let
      val acctKey : (UcData.oltp_account, int) V1Rel.key =
        V1Rel.uniqueKey {name = "accountId", get = #accountId, ordHash = OrdHash.int}
      val acctBranchKey : (UcData.oltp_account, string) V1Rel.key =
        V1Rel.secondaryKey {name = "branch", unique = false, get = #branch, ordHash = OrdHash.string}
      fun acctEq (a : UcData.oltp_account, b : UcData.oltp_account) : bool =
        #accountId a = #accountId b andalso #branch a = #branch b andalso
        #tier a = #tier b andalso realEq (#balance a, #balance b) andalso #status a = #status b
      val acctCols = [
        V1Rel.Col.int ("accountId", #accountId),
        V1Rel.Col.string ("branch", #branch),
        V1Rel.Col.int ("tier", #tier),
        V1Rel.Col.real ("balance", #balance),
        V1Rel.Col.string ("status", #status)
      ]
      val acctSpec = V1Rel.spec {
        name = SOME UcContract.uc03Oltp,
        policy = V1Rel.EagerAvl,
        keys = [V1Rel.anyKey acctKey, V1Rel.anyKey acctBranchKey],
        rowEqual = SOME acctEq,
        columns = acctCols,
        fds = [(["accountId"], ["branch", "tier", "balance", "status"])]
      }
      val r0 = V1Rel.fromList acctSpec UcData.uc3InitialAccounts
      val r1 = List.foldl (fn (op0, rel) =>
        case op0 of
          UcData.OInsert a => V1Rel.insert a rel
        | UcData.OUpsert a => V1Rel.upsert a rel
        | UcData.ODelete id => V1Rel.delete acctKey id rel) r0 UcData.uc3Batch

      val {lo, hi} = UcData.uc3RangeBounds
      val ranged = V1Rel.rangeLookup acctKey (lo, hi) r1
      val rangedNyc = List.filter (fn a => #branch a = UcData.uc3SecondaryBranch) ranged
      val oltpOrd = V1Window.fromOrderedList {
        name = SOME UcContract.uc03Oltp,
        columns = acctCols,
        fds = [(["accountId"], ["branch", "tier", "balance", "status"])]
      } rangedNyc

      fun sumBalance (rel : UcData.oltp_account V1Rel.rel) : real =
        V1Rel.Agg.run (V1Rel.Agg.sumReal #balance) (V1Rel.toList rel)

      val probeFound = List.length (List.filter (fn k =>
        Option.isSome (V1Rel.lookup acctKey k r0)) UcData.uc3ProbeKeys)

      val idemOk =
        (V1Rel.size (V1Rel.insert UcData.uc3IdempotentRow r0) = V1Rel.size r0)
        handle V1Rel.KeyConflict _ => false
      val conflictCaught =
        (ignore (V1Rel.insert UcData.uc3ConflictRow r0); false)
        handle V1Rel.KeyConflict _ => true

      type snap_row = {metric : string, intVal : int, realVal : real}
      val snapKey : (snap_row, string) V1Rel.key =
        V1Rel.uniqueKey {name = "metric", get = #metric, ordHash = OrdHash.string}
      val snapRel = V1Rel.fromList (V1Rel.spec {
        name = SOME UcContract.uc03Snapshot,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey snapKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.string ("metric", #metric),
          V1Rel.Col.int ("intVal", #intVal),
          V1Rel.Col.real ("realVal", #realVal)
        ],
        fds = [(["metric"], ["intVal", "realVal"])]
      }) [
        {metric = "before_batch_count", intVal = V1Rel.size r0, realVal = sumBalance r0},
        {metric = "after_batch_count", intVal = V1Rel.size r1, realVal = sumBalance r1},
        {metric = "probe_found_count", intVal = probeFound, realVal = 0.0},
        {metric = "conflict_caught", intVal = if conflictCaught andalso idemOk then 1 else 0, realVal = 0.0}
      ]
    in
      [
        V1Window.toCanonical {workload = UcContract.uc03Oltp} oltpOrd,
        V1Rel.toCanonical {workload = UcContract.uc03Snapshot} snapRel
      ]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  fun runUc4 () : ParityHarness.table list =
    let
      val missingToks = #missingTokens Csv.defaultConfig
      fun isMissing (s : string) : bool = List.exists (fn t => t = s) missingToks
      fun parseOptReal (s : string) : real option =
        if isMissing s then NONE
        else
          case Real.fromString s of
            SOME x => if Real.isFinite x then SOME x else NONE
          | NONE => NONE
      fun parseOptStr (s : string) : string option =
        if isMissing s then NONE else SOME s

      type raw_etl_row = {
        id : int, region : string, product : string, amount : real option, note : string option
      }
      val rawKey : (raw_etl_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
      val rawSpec = V1Rel.spec {
        name = SOME "uc4_raw",
        policy = V1Rel.EagerAvl,
        keys = [V1Rel.anyKey rawKey],
        rowEqual = SOME (fn (a, b) =>
          #id a = #id b andalso #region a = #region b andalso #product a = #product b
          andalso optRealEq (#amount a, #amount b) andalso optStrEq (#note a, #note b)),
        columns = [
          V1Rel.Col.int ("id", #id),
          V1Rel.Col.string ("region", #region),
          V1Rel.Col.string ("product", #product),
          V1Rel.Col.realOpt ("amount", #amount),
          V1Rel.Col.stringOpt ("note", #note)
        ],
        fds = []
      }
      val rawRel = V1Rel.fromCsv {
        config = Csv.defaultConfig,
        spec = rawSpec,
        parseRow = fn (_, [idS, reg, prod, amtS, noteS]) => {
          id = Option.valOf (Int.fromString idS),
          region = reg,
          product = prod,
          amount = parseOptReal amtS,
          note = parseOptStr noteS
        }
        | _ => raise Fail "uc04: invalid CSV row"
      } UcData.uc4DirtyCsv

      val rawDescRel = V1Rel.describe rawRel
      val descNameKey : (V1Rel.describe_row, string) V1Rel.key =
        V1Rel.uniqueKey {name = "column", get = #column, ordHash = OrdHash.string}
      val rawAmtDesc = Option.valOf (V1Rel.lookup descNameKey "amount" rawDescRel)

      (* Drop note = "Drop if null" *)
      val noDropRel = V1Rel.dropMissing (fn r =>
        case #note r of
          SOME "Drop if null" => false
        | _ => true) rawRel

      (* Deduplicate on (region, product, amount, note) keeping lowest id *)
      val dedupKeyOh = OrdHash.pair (
        OrdHash.pair (OrdHash.string, OrdHash.string),
        OrdHash.pair (OrdHash.option OrdHash.realTotal, OrdHash.option OrdHash.string))
      val dedupRel = V1Rel.dropDuplicatesBy {
        get = fn r => ((#region r, #product r), (#amount r, #note r)),
        ordHash = dedupKeyOh,
        keep = V1Rel.KeepFirst
      } noDropRel

      (* Fill missing note with "N/A" and missing amount with product group mean *)
      type grp_mean = {product : string, meanAmt : real}
      val gmKey : (grp_mean, string) V1Rel.key =
        V1Rel.uniqueKey {name = "product", get = #product, ordHash = OrdHash.string}
      val gmSpec = V1Rel.simpleSpec {policy = defaultPolicy, primary = V1Rel.anyKey gmKey, rowEqual = NONE}

      val noteFilled = V1Rel.fillMissing (fn r =>
        case #note r of
          SOME _ => r
        | NONE => {
            id = #id r, region = #region r, product = #product r,
            amount = #amount r, note = SOME "N/A"
          }) dedupRel

      val filledOptRel = V1Rel.fillMissingWith (fn curRel =>
        let
          val meansRel = V1Rel.groupBy {
            get = #product,
            ordHash = OrdHash.string,
            spec = gmSpec,
            build = fn (prod, rs) =>
              let
                val finites = List.mapPartial #amount rs
                val vec = Vector.fromList finites
                val m = if Vector.length vec = 0 then 0.0 else #mean (Stats.summarize vec)
              in
                {product = prod, meanAmt = m}
              end
          } curRel
        in
          fn r =>
            case #amount r of
              SOME _ => r
            | NONE =>
                let
                  val gm = Option.valOf (V1Rel.lookup gmKey (#product r) meansRel)
                in
                  {
                    id = #id r, region = #region r, product = #product r,
                    amount = SOME (#meanAmt gm), note = #note r
                  }
                end
        end) noteFilled

      type clean_etl_row = {id : int, region : string, product : string, amount : real, note : string}
      val cleanKey : (clean_etl_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
      val etlRel = V1Rel.project {
        spec = V1Rel.spec {
          name = SOME UcContract.uc04Etl,
          policy = defaultPolicy,
          keys = [V1Rel.anyKey cleanKey],
          rowEqual = NONE,
          columns = [
            V1Rel.Col.int ("id", #id),
            V1Rel.Col.string ("region", #region),
            V1Rel.Col.string ("product", #product),
            V1Rel.Col.real ("amount", #amount),
            V1Rel.Col.string ("note", #note)
          ],
          fds = []
        },
        map = fn r => {
          id = #id r,
          region = #region r,
          product = #product r,
          amount = Option.valOf (#amount r),
          note = Option.valOf (#note r)
        }
      } filledOptRel

      val cleanDescRel = V1Rel.describe etlRel
      val cleanAmtDesc = Option.valOf (V1Rel.lookup descNameKey "amount" cleanDescRel)

      type desc_out = {
        metric : string, count : int, mean : real, std : real, min : real, median : real, max : real
      }
      val descOutKey : (desc_out, string) V1Rel.key =
        V1Rel.uniqueKey {name = "metric", get = #metric, ordHash = OrdHash.string}
      fun toDescOut (nm : string, d : V1Rel.describe_row) : desc_out = {
        metric = nm,
        count = #count d,
        mean = Option.valOf (#mean d),
        std = Option.valOf (#std d),
        min = Option.valOf (#min d),
        median = Option.valOf (#median d),
        max = Option.valOf (#max d)
      }
      val uc4DescRel = V1Rel.fromList (V1Rel.spec {
        name = SOME UcContract.uc04Describe,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey descOutKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.string ("metric", #metric),
          V1Rel.Col.int ("count", #count),
          V1Rel.Col.real ("mean", #mean),
          V1Rel.Col.real ("std", #std),
          V1Rel.Col.real ("min", #min),
          V1Rel.Col.real ("median", #median),
          V1Rel.Col.real ("max", #max)
        ],
        fds = []
      }) [
        toDescOut ("amount_raw", rawAmtDesc),
        toDescOut ("amount_clean", cleanAmtDesc)
      ]

      (* Pivot & Melt *)
      val pivInKey : (UcData.uc4_pivot_row, string * string) V1Rel.key =
        V1Rel.uniqueKey {
          name = "rp",
          get = fn r => (#region r, #product r),
          ordHash = pairStrOrdHash ()
        }
      val pivInRegKey : (UcData.uc4_pivot_row, string) V1Rel.key =
        V1Rel.secondaryKey {name = "region", unique = false, get = #region, ordHash = OrdHash.string}
      val pivInSpec = V1Rel.spec {
        name = SOME UcContract.uc04Melt,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey pivInKey, V1Rel.anyKey pivInRegKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.string ("region", #region),
          V1Rel.Col.string ("product", #product),
          V1Rel.Col.real ("sales", #sales)
        ],
        fds = []
      }
      val pivInRel = V1Rel.fromList pivInSpec UcData.uc4StaticPivotRows

      type wide_row = {region : string, laptop : real, phone : real, tablet : real}
      val wideKey : (wide_row, string) V1Rel.key =
        V1Rel.uniqueKey {name = "region", get = #region, ordHash = OrdHash.string}
      val wideSpec = V1Rel.spec {
        name = SOME UcContract.uc04Pivot,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey wideKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.string ("region", #region),
          V1Rel.Col.real ("Laptop", #laptop),
          V1Rel.Col.real ("Phone", #phone),
          V1Rel.Col.real ("Tablet", #tablet)
        ],
        fds = []
      }
      val pivotRel = V1Rel.pivot {
        rowKey = pivInRegKey,
        colKey = #product,
        colOrdHash = OrdHash.string,
        agg = V1Rel.Agg.run (V1Rel.Agg.sumReal #sales),
        spec = wideSpec,
        build = fn (reg, getCol) => {
          region = reg,
          laptop = Option.getOpt (getCol "Laptop", 0.0),
          phone = Option.getOpt (getCol "Phone", 0.0),
          tablet = Option.getOpt (getCol "Tablet", 0.0)
        }
      } pivInRel

      val meltRel = V1Rel.melt {
        spec = pivInSpec,
        unpivot = fn w => [
          {region = #region w, product = "Laptop", sales = #laptop w},
          {region = #region w, product = "Phone", sales = #phone w},
          {region = #region w, product = "Tablet", sales = #tablet w}
        ]
      } pivotRel

      (* Explode *)
      val nestKey : (UcData.uc4_nested_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "itemId", get = #itemId, ordHash = OrdHash.int}
      val nestRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey nestKey, rowEqual = NONE
      }) UcData.uc4NestedTagRows
      type tag_row = {itemId : int, tag : string}
      val tagKey : (tag_row, int * string) V1Rel.key =
        V1Rel.uniqueKey {
          name = "it",
          get = fn r => (#itemId r, #tag r),
          ordHash = OrdHash.pair (OrdHash.int, OrdHash.string)
        }
      val explodeRel = V1Rel.explode {
        items = #tags,
        spec = V1Rel.spec {
          name = SOME UcContract.uc04Explode,
          policy = defaultPolicy,
          keys = [V1Rel.anyKey tagKey],
          rowEqual = NONE,
          columns = [
            V1Rel.Col.int ("itemId", #itemId),
            V1Rel.Col.string ("tag", #tag)
          ],
          fds = []
        },
        makeRow = fn (r, tg) => {itemId = #itemId r, tag = tg}
      } nestRel
    in
      [
        V1Rel.toCanonical {workload = UcContract.uc04Etl} etlRel,
        V1Rel.toCanonical {workload = UcContract.uc04Describe} uc4DescRel,
        V1Rel.toCanonical {workload = UcContract.uc04Pivot} pivotRel,
        V1Rel.toCanonical {workload = UcContract.uc04Melt} meltRel,
        V1Rel.toCanonical {workload = UcContract.uc04Explode} explodeRel
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series                            *)
  (* ================================================================ *)

  fun runUc5 () : ParityHarness.table list =
    let
      val quoteKey : (UcData.uc5_quote, int) V1Rel.key =
        V1Rel.uniqueKey {name = "quoteId", get = #quoteId, ordHash = OrdHash.int}
      val quoteRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey quoteKey, rowEqual = NONE
      }) UcData.uc5Quotes
      val quoteOrd = V1Window.orderBy (fn (a, b) =>
        case String.compare (#symbol a, #symbol b) of
          EQUAL => Int.compare (#tsMs a, #tsMs b)
        | ord => ord) quoteRel

      val tradeKey : (UcData.uc5_trade, int) V1Rel.key =
        V1Rel.uniqueKey {name = "tradeId", get = #tradeId, ordHash = OrdHash.int}
      val tradeRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey tradeKey, rowEqual = NONE
      }) UcData.uc5Trades
      val tradeOrd = V1Window.orderBy (fn (a, b) =>
        case String.compare (#symbol a, #symbol b) of
          EQUAL => Int.compare (#tradeId a, #tradeId b)
        | ord => ord) tradeRel

      type asof_row = {
        tradeId : int, symbol : string, tsMs : int, tradePx : real, bidPx : real option
      }
      val asofCols = [
        V1Rel.Col.int ("tradeId", #tradeId),
        V1Rel.Col.string ("symbol", #symbol),
        V1Rel.Col.int ("tsMs", #tsMs),
        V1Rel.Col.real ("tradePx", #tradePx),
        V1Rel.Col.realOpt ("bidPx", #bidPx)
      ]
      val asofOrd = V1Window.asofJoin {
        direction = V1Window.Backward,
        byLeft = #symbol,
        byRight = #symbol,
        byOrdHash = OrdHash.string,
        timeLeft = #tsMs,
        timeRight = #tsMs,
        cmpTime = Int.compare,
        distance = fn (a, b) => Real.fromInt (Int.abs (a - b)),
        tolerance = SOME (Real.fromInt UcData.uc5AsofToleranceMs),
        columns = asofCols,
        combine = fn (t : UcData.uc5_trade, oq : UcData.uc5_quote option) => {
          tradeId = #tradeId t,
          symbol = #symbol t,
          tsMs = #tsMs t,
          tradePx = #tradePx t,
          bidPx = Option.map #bidPx oq
        }
      } (tradeOrd, quoteOrd)

      (* OHLCV resampling *)
      val barKey : (UcData.uc5_tick_bar, string * CivilDate.t * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "sym_dt_seq",
          get = fn b => (#symbol b, #date b, #seq b),
          ordHash = OrdHash.triple (OrdHash.string, OrdHash.civilDate, OrdHash.int)
        }
      val barRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey barKey, rowEqual = NONE
      }) UcData.uc5IntradayBars

      type ohlcv_row = {
        symbol : string, date : CivilDate.t,
        openPx : real, high : real, low : real, close : real, volume : real
      }
      val ohlcvKey : (ohlcv_row, string * CivilDate.t) V1Rel.key =
        V1Rel.uniqueKey {
          name = "sym_dt",
          get = fn r => (#symbol r, #date r),
          ordHash = pairStrDateOrdHash ()
        }
      val ohlcvCols = [
        V1Rel.Col.string ("symbol", #symbol),
        V1Rel.Col.date ("date", #date),
        V1Rel.Col.real ("open", #openPx),
        V1Rel.Col.real ("high", #high),
        V1Rel.Col.real ("low", #low),
        V1Rel.Col.real ("close", #close),
        V1Rel.Col.real ("volume", #volume)
      ]
      val ohlcvRel = V1Rel.groupBy {
        get = fn b => (#symbol b, #date b),
        ordHash = pairStrDateOrdHash (),
        spec = V1Rel.spec {
          name = SOME UcContract.uc05Ohlcv,
          policy = defaultPolicy,
          keys = [V1Rel.anyKey ohlcvKey],
          rowEqual = NONE,
          columns = ohlcvCols,
          fds = []
        },
        build = fn ((sym, dt), rs) =>
          let
            val sorted = ListSort.sort (fn (a, b) => Int.compare (#seq a, #seq b)) rs
          in
            {
              symbol = sym,
              date = dt,
              openPx = Option.valOf (V1Rel.Agg.run (V1Rel.Agg.first #price) sorted),
              high = Option.valOf (V1Rel.Agg.run (V1Rel.Agg.maxReal #price) sorted),
              low = Option.valOf (V1Rel.Agg.run (V1Rel.Agg.minReal #price) sorted),
              close = Option.valOf (V1Rel.Agg.run (V1Rel.Agg.last #price) sorted),
              volume = V1Rel.Agg.run (V1Rel.Agg.sumReal #volume) sorted
            }
          end
      } barRel

      val ohlcvOrd = V1Window.orderBy (fn (a, b) =>
        case String.compare (#symbol a, #symbol b) of
          EQUAL => CivilDate.compare (#date a, #date b)
        | ord => ord) ohlcvRel

      (* Partitioned window computations *)
      type win_row = {
        symbol : string, date : CivilDate.t, close : real,
        prevClose : real, ret : real, sma20 : real, vol20 : real,
        drawdown : real, rank : int
      }
      val winCols = [
        V1Rel.Col.string ("symbol", #symbol),
        V1Rel.Col.date ("date", #date),
        V1Rel.Col.real ("close", #close),
        V1Rel.Col.real ("prevClose", #prevClose),
        V1Rel.Col.real ("ret", #ret),
        V1Rel.Col.real ("sma20", #sma20),
        V1Rel.Col.real ("vol20", #vol20),
        V1Rel.Col.real ("drawdown", #drawdown),
        V1Rel.Col.int ("rank", #rank)
      ]

      val parts = V1Window.partitionBy {
        get = #symbol,
        ordHash = OrdHash.string,
        order = fn (a, b) => CivilDate.compare (#date a, #date b)
      } ohlcvRel

      val aaplChartRef : {
        dates : CivilDate.t list, closes : real list, sma20 : real list, vol20 : real list
      } option ref = ref NONE

      fun processSym (sym : string, partOrd : ohlcv_row V1Window.ordered) : win_row list =
        let
          val vec = V1Window.toVector partOrd
          val n = Vector.length vec
          val prevVec = V1Window.evalWindow (V1Window.lag (1, #close)) partOrd
          val smaVec = V1Window.evalWindow (V1Window.rollingCountMean {window = 20, minPeriods = 20, get = #close}) partOrd
          val volVec = V1Window.evalWindow (V1Window.rollingCountStd {window = 20, minPeriods = 20, get = #close}) partOrd
          val cmaxVec = V1Window.evalWindow (V1Window.cummax #close) partOrd

          val descOrd = V1Window.reorder (fn (a, b) => realCmp (#close b, #close a)) partOrd
          val descVec = V1Window.toVector descOrd
          val rkVec = V1Window.evalWindow (V1Window.rank (fn (a, b) => realCmp (#close b, #close a))) descOrd

          type dt_rk = {date : CivilDate.t, rank : int}
          val dtRkKey : (dt_rk, CivilDate.t) V1Rel.key =
            V1Rel.uniqueKey {name = "date", get = #date, ordHash = OrdHash.civilDate}
          val rkRel = V1Rel.fromList (V1Rel.simpleSpec {
            policy = defaultPolicy, primary = V1Rel.anyKey dtRkKey, rowEqual = NONE
          }) (List.tabulate (n, fn i => {date = #date (Vector.sub (descVec, i)), rank = Vector.sub (rkVec, i)}))

          val () =
            if sym = "AAPL" then
              aaplChartRef := SOME {
                dates = List.tabulate (n, fn i => #date (Vector.sub (vec, i))),
                closes = List.tabulate (n, fn i => #close (Vector.sub (vec, i))),
                sma20 = List.tabulate (n - 19, fn k => Option.valOf (Vector.sub (smaVec, k + 19))),
                vol20 = List.tabulate (n - 19, fn k => Option.valOf (Vector.sub (volVec, k + 19)))
              }
            else ()

          fun mkWin i =
            let
              val r = Vector.sub (vec, i)
              val cl = #close r
              val prev = Option.valOf (Vector.sub (prevVec, i))
              val cm = Vector.sub (cmaxVec, i)
              val rk = #rank (Option.valOf (V1Rel.lookup dtRkKey (#date r) rkRel))
            in
              {
                symbol = #symbol r,
                date = #date r,
                close = cl,
                prevClose = prev,
                ret = (cl - prev) / prev,
                sma20 = Option.valOf (Vector.sub (smaVec, i)),
                vol20 = Option.valOf (Vector.sub (volVec, i)),
                drawdown = (cl - cm) / cm,
                rank = rk
              }
            end
        in
          if n <= 19 then []
          else List.tabulate (n - 19, fn k => mkWin (k + 19))
        end

      val allWinRows = List.concat (List.map processSym parts)
      val winOrd = V1Window.fromOrderedList {
        name = SOME UcContract.uc05Window,
        columns = winCols,
        fds = []
      } allWinRows

      val _ =
        case !aaplChartRef of
          SOME chartData =>
            ignore (UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v1.svg" chartData)
        | NONE => raise Fail "uc05: missing AAPL series for chart"
    in
      [
        V1Window.toCanonical {workload = UcContract.uc05Asof} asofOrd,
        V1Window.toCanonical {workload = UcContract.uc05Ohlcv} ohlcvOrd,
        V1Window.toCanonical {workload = UcContract.uc05Window} winOrd
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns & Datalog Fixpoint          *)
  (* ================================================================ *)

  fun runUc6 () : ParityHarness.table list =
    let
      val edgeKey : (UcData.uc6_edge, int * int) V1Rel.key =
        V1Rel.uniqueKey {name = "edge", get = fn e => (#src e, #dst e), ordHash = pairIntOrdHash ()}
      val edgeSrcKey : (UcData.uc6_edge, int) V1Rel.key =
        V1Rel.secondaryKey {name = "src", unique = false, get = #src, ordHash = OrdHash.int}
      val edgeDstKey : (UcData.uc6_edge, int) V1Rel.key =
        V1Rel.secondaryKey {name = "dst", unique = false, get = #dst, ordHash = OrdHash.int}
      val edgeRel = V1Rel.fromList (V1Rel.spec {
        name = SOME "edges",
        policy = V1Rel.LazyMemo,
        keys = [V1Rel.anyKey edgeKey, V1Rel.anyKey edgeSrcKey, V1Rel.anyKey edgeDstKey],
        rowEqual = SOME (fn (a, b) => #src a = #src b andalso #dst a = #dst b),
        columns = [V1Rel.Col.int ("src", #src), V1Rel.Col.int ("dst", #dst)],
        fds = []
      }) UcData.uc6GraphEdges

      val incEdges = V1Rel.select (fn e => #src e < #dst e) edgeRel

      (* Triangles: E(x,y) /\ E(y,z) /\ E(z,x), x < y < z *)
      type tri_row = {x : int, y : int, z : int}
      val triKey : (tri_row, int * int * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "xyz",
          get = fn r => (#x r, #y r, #z r),
          ordHash = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.int)
        }
      val triSpec = V1Rel.spec {
        name = SOME UcContract.uc06Triangles,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey triKey],
        rowEqual = SOME (fn (a, b) => #x a = #x b andalso #y a = #y b andalso #z a = #z b),
        columns = [
          V1Rel.Col.int ("x", #x),
          V1Rel.Col.int ("y", #y),
          V1Rel.Col.int ("z", #z)
        ],
        fds = []
      }
      val triCand = V1Rel.equijoin {
        leftKey = edgeDstKey,
        rightKey = edgeSrcKey,
        spec = triSpec,
        combine = fn (e1, e2) => {x = #src e1, y = #dst e1, z = #dst e2}
      } (incEdges, incEdges)
      val triRel = V1Rel.select (fn r =>
        #x r < #y r andalso #y r < #z r andalso
        V1Rel.memberKey edgeKey (#z r, #x r) edgeRel) triCand

      (* 4-cliques: all 6 directed pairs (a,b),(a,c),(a,d),(b,c),(b,d),(c,d), a<b<c<d *)
      type t3 = {a : int, b : int, c : int}
      val t3Key : (t3, int * int * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "abc",
          get = fn r => (#a r, #b r, #c r),
          ordHash = OrdHash.triple (OrdHash.int, OrdHash.int, OrdHash.int)
        }
      val t3AKey : (t3, int) V1Rel.key =
        V1Rel.secondaryKey {name = "a", unique = false, get = #a, ordHash = OrdHash.int}
      val t3Spec = V1Rel.spec {
        name = NONE, policy = V1Rel.LazyMemo,
        keys = [V1Rel.anyKey t3Key, V1Rel.anyKey t3AKey],
        rowEqual = SOME (fn (x, y) => #a x = #a y andalso #b x = #b y andalso #c x = #c y),
        columns = [], fds = []
      }
      val c3Cand = V1Rel.equijoin {
        leftKey = edgeSrcKey,
        rightKey = edgeSrcKey,
        spec = t3Spec,
        combine = fn (e1, e2) => {a = #src e1, b = #dst e1, c = #dst e2}
      } (incEdges, incEdges)
      val c3Rel = V1Rel.select (fn r =>
        #a r < #b r andalso #b r < #c r andalso
        V1Rel.memberKey edgeKey (#b r, #c r) edgeRel) c3Cand

      type quad_row = {a : int, b : int, c : int, d : int}
      val quadKey : (quad_row, (int * int) * (int * int)) V1Rel.key =
        V1Rel.uniqueKey {
          name = "abcd",
          get = fn r => ((#a r, #b r), (#c r, #d r)),
          ordHash = OrdHash.pair (pairIntOrdHash (), pairIntOrdHash ())
        }
      val quadSpec = V1Rel.spec {
        name = SOME UcContract.uc06Cliques4,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey quadKey],
        rowEqual = SOME (fn (x, y) =>
          #a x = #a y andalso #b x = #b y andalso #c x = #c y andalso #d x = #d y),
        columns = [
          V1Rel.Col.int ("a", #a),
          V1Rel.Col.int ("b", #b),
          V1Rel.Col.int ("c", #c),
          V1Rel.Col.int ("d", #d)
        ],
        fds = []
      }
      val c4Cand = V1Rel.equijoin {
        leftKey = t3AKey,
        rightKey = edgeSrcKey,
        spec = quadSpec,
        combine = fn (t, e) => {a = #a t, b = #b t, c = #c t, d = #dst e}
      } (c3Rel, incEdges)
      val cliques4Rel = V1Rel.select (fn r =>
        #c r < #d r andalso
        V1Rel.memberKey edgeKey (#b r, #d r) edgeRel andalso
        V1Rel.memberKey edgeKey (#c r, #d r) edgeRel) c4Cand

      (* Diamonds: E(a,b)/\E(a,c)/\E(b,d)/\E(c,d), b<c, all 4 distinct *)
      val t3BKey : (t3, int) V1Rel.key =
        V1Rel.secondaryKey {name = "b", unique = false, get = #b, ordHash = OrdHash.int}
      val diam3Spec = V1Rel.spec {
        name = NONE, policy = V1Rel.LazyMemo,
        keys = [V1Rel.anyKey t3Key, V1Rel.anyKey t3BKey],
        rowEqual = SOME (fn (x, y) => #a x = #a y andalso #b x = #b y andalso #c x = #c y),
        columns = [], fds = []
      }
      val d3Cand = V1Rel.equijoin {
        leftKey = edgeSrcKey,
        rightKey = edgeSrcKey,
        spec = diam3Spec,
        combine = fn (e1, e2) => {a = #src e1, b = #dst e1, c = #dst e2}
      } (edgeRel, edgeRel)
      val d3Filt = V1Rel.select (fn r =>
        #b r < #c r andalso #a r <> #b r andalso #a r <> #c r) d3Cand

      val diamSpec = V1Rel.spec {
        name = SOME UcContract.uc06Diamonds,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey quadKey],
        rowEqual = SOME (fn (x, y) =>
          #a x = #a y andalso #b x = #b y andalso #c x = #c y andalso #d x = #d y),
        columns = [
          V1Rel.Col.int ("a", #a),
          V1Rel.Col.int ("b", #b),
          V1Rel.Col.int ("c", #c),
          V1Rel.Col.int ("d", #d)
        ],
        fds = []
      }
      val d4Cand = V1Rel.equijoin {
        leftKey = t3BKey,
        rightKey = edgeSrcKey,
        spec = diamSpec,
        combine = fn (t, e) => {a = #a t, b = #b t, c = #c t, d = #dst e}
      } (d3Filt, edgeRel)
      val diamondsRel = V1Rel.select (fn r =>
        #a r <> #d r andalso #b r <> #d r andalso #c r <> #d r andalso
        V1Rel.memberKey edgeKey (#c r, #d r) edgeRel) d4Cand

      (* Transitive closure of uc6BomEdges via semi-naive fixpoint *)
      val reachSpec = V1Rel.spec {
        name = SOME UcContract.uc06Reach,
        policy = V1Rel.LazyMemo,
        keys = [V1Rel.anyKey edgeKey, V1Rel.anyKey edgeSrcKey, V1Rel.anyKey edgeDstKey],
        rowEqual = SOME (fn (a, b) => #src a = #src b andalso #dst a = #dst b),
        columns = [V1Rel.Col.int ("src", #src), V1Rel.Col.int ("dst", #dst)],
        fds = []
      }
      val bomBase = V1Rel.fromList reachSpec
        (List.map (fn b => {src = #parent b, dst = #child b}) UcData.uc6BomEdges)
      fun fixpoint (reach, delta) =
        if V1Rel.isEmpty delta then reach
        else
          let
            val cand = V1Rel.equijoin {
              leftKey = edgeDstKey,
              rightKey = edgeSrcKey,
              spec = reachSpec,
              combine = fn (r1, r2) => {src = #src r1, dst = #dst r2}
            } (delta, bomBase)
            val next = V1Rel.difference (cand, reach)
          in
            fixpoint (V1Rel.union (reach, next), next)
          end
      val reachRel = fixpoint (bomBase, bomBase)
    in
      [
        V1Rel.toCanonical {workload = UcContract.uc06Triangles} triRel,
        V1Rel.toCanonical {workload = UcContract.uc06Cliques4} cliques4Rel,
        V1Rel.toCanonical {workload = UcContract.uc06Diamonds} diamondsRel,
        V1Rel.toCanonical {workload = UcContract.uc06Reach} reachRel
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance (IVM)                *)
  (* ================================================================ *)

  fun runUc7 () : ParityHarness.table list =
    let
      val pol = V1Rel.EagerHash
      val custKey : (UcData.uc7_customer, int) V1Rel.key =
        V1Rel.uniqueKey {name = "custId", get = #custId, ordHash = OrdHash.int}
      val activeCusts = V1Rel.select #active (V1Rel.fromList (V1Rel.simpleSpec {
        policy = pol, primary = V1Rel.anyKey custKey, rowEqual = NONE
      }) UcData.uc7Customers)

      val ordKey : (UcData.uc7_order, int) V1Rel.key =
        V1Rel.uniqueKey {name = "orderId", get = #orderId, ordHash = OrdHash.int}
      val ordCustKey : (UcData.uc7_order, int) V1Rel.key =
        V1Rel.secondaryKey {name = "custId", unique = false, get = #custId, ordHash = OrdHash.int}
      val initOrds = V1Rel.select (fn o1 => #priority o1 <= 2) (V1Rel.fromList (V1Rel.spec {
        name = NONE, policy = pol,
        keys = [V1Rel.anyKey ordKey, V1Rel.anyKey ordCustKey],
        rowEqual = NONE, columns = [], fds = []
      }) UcData.uc7Orders)

      type view_row = {orderId : int, custId : int, segment : string, amount : real}
      val viewKey : (view_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "orderId", get = #orderId, ordHash = OrdHash.int}
      val viewSpec = V1Rel.simpleSpec {
        policy = pol, primary = V1Rel.anyKey viewKey,
        rowEqual = SOME (fn (a, b) => #orderId a = #orderId b)
      }
      val view0 = V1Rel.equijoin {
        leftKey = custKey, rightKey = ordCustKey,
        spec = viewSpec,
        combine = fn (c, o1) => {
          orderId = #orderId o1,
          custId = #custId c,
          segment = #segment c,
          amount = #amount o1
        }
      } (activeCusts, initOrds)

      type seg_agg = {segment : string, orderCount : int, totalAmount : real}
      val segKey : (seg_agg, string) V1Rel.key =
        V1Rel.uniqueKey {name = "segment", get = #segment, ordHash = OrdHash.string}
      val segSpec = V1Rel.spec {
        name = SOME UcContract.uc07Ivm,
        policy = pol,
        keys = [V1Rel.anyKey segKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.string ("segment", #segment),
          V1Rel.Col.int ("orderCount", #orderCount),
          V1Rel.Col.real ("totalAmount", #totalAmount)
        ],
        fds = [(["segment"], ["orderCount", "totalAmount"])]
      }
      val agg0 = V1Rel.groupBy {
        get = #segment,
        ordHash = OrdHash.string,
        spec = segSpec,
        build = fn (seg, rs) => {
          segment = seg,
          orderCount = V1Rel.Agg.run V1Rel.Agg.count rs,
          totalAmount = V1Rel.Agg.run (V1Rel.Agg.sumReal #amount) rs
        }
      } view0

      type hist_row = {batchId : int, rowCount : int, totalSum : real}
      val histCols = [
        V1Rel.Col.int ("batchId", #batchId),
        V1Rel.Col.int ("rowCount", #rowCount),
        V1Rel.Col.real ("totalSum", #totalSum)
      ]

      fun summarizeAgg (aRel : seg_agg V1Rel.rel) : int * real =
        let
          val rows = V1Rel.toList aRel
          val cnt = List.foldl (fn (r, s) => s + #orderCount r) 0 rows
          val tot = List.foldl (fn (r, s) => s + #totalAmount r) 0.0 rows
        in
          (cnt, tot)
        end

      fun applyDelta (d : UcData.uc7_delta, (vRel, aRel)) =
        let
          val ord = #order d
        in
          if #priority ord > 2 then (vRel, aRel)
          else
            case V1Rel.lookup custKey (#custId ord) activeCusts of
              NONE => (vRel, aRel)
            | SOME c =>
                let
                  val seg = #segment c
                  val amt = #amount ord
                in
                  if #sign d = 1 then
                    let
                      val vRel' = V1Rel.insert {
                        orderId = #orderId ord, custId = #custId ord,
                        segment = seg, amount = amt
                      } vRel
                      val aRel' = V1Rel.insertWith (fn (old, new) => {
                        segment = #segment old,
                        orderCount = #orderCount old + #orderCount new,
                        totalAmount = #totalAmount old + #totalAmount new
                      }) {segment = seg, orderCount = 1, totalAmount = amt} aRel
                    in
                      (vRel', aRel')
                    end
                  else
                    case V1Rel.lookup viewKey (#orderId ord) vRel of
                      NONE => (vRel, aRel)
                    | SOME existing =>
                        let
                          val vRel' = V1Rel.delete viewKey (#orderId ord) vRel
                          val aRel' = V1Rel.insertWith (fn (old, new) => {
                            segment = #segment old,
                            orderCount = #orderCount old + #orderCount new,
                            totalAmount = #totalAmount old + #totalAmount new
                          }) {segment = seg, orderCount = ~1, totalAmount = ~(#amount existing)} aRel
                        in
                          (vRel', aRel')
                        end
                end
        end

      val (c0, s0) = summarizeAgg agg0
      val initHist = {batchId = 0, rowCount = c0, totalSum = s0}

      fun stepBatch (b : UcData.uc7_batch, (vRel, aRel, histRev)) =
        let
          val (vRel', aRel') = List.foldl applyDelta (vRel, aRel) (#orderDeltas b)
          val (c, s) = summarizeAgg aRel'
          val h = {batchId = #batchId b, rowCount = c, totalSum = s}
        in
          (vRel', aRel', h :: histRev)
        end

      val (_, finalAgg, histRev) = List.foldl stepBatch (view0, agg0, [initHist]) UcData.uc7Batches
      val cleanAgg = V1Rel.select (fn r => #orderCount r > 0) finalAgg
      val histOrd = V1Window.fromOrderedList {
        name = SOME UcContract.uc07History,
        columns = histCols,
        fds = []
      } (List.rev histRev)
    in
      [
        V1Rel.toCanonical {workload = UcContract.uc07Ivm} cleanAgg,
        V1Window.toCanonical {workload = UcContract.uc07History} histOrd
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  fun runUc8 () : ParityHarness.table list =
    let
      val instKey : (UcData.uc8_instrument, int) V1Rel.key =
        V1Rel.uniqueKey {name = "instId", get = #instId, ordHash = OrdHash.int}
      val instRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey instKey, rowEqual = NONE
      }) UcData.uc8Instruments

      val metaKey : (UcData.uc8_rating_meta, UcData.credit_rating) V1Rel.key =
        V1Rel.uniqueKey {
          name = "rating",
          get = #rating,
          ordHash = UcData.creditRatingOrdHash
        }
      val metaRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey metaKey, rowEqual = NONE
      }) UcData.uc8RatingMeta

      val instRatingKey : (UcData.uc8_instrument, UcData.credit_rating) V1Rel.key =
        V1Rel.secondaryKey {
          name = "rating", unique = false,
          get = #rating, ordHash = UcData.creditRatingOrdHash
        }
      val minWeight = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)
      val filteredInst = V1Rel.select (fn r => Rational.> (#weight r, minWeight)) instRel

      type uc8_out = {
        instId : int,
        rating : string,
        weight : string,
        spreadBall : real,
        maturity : CivilDate.t,
        termStr : string,
        investmentGrade : bool
      }
      val outKey : (uc8_out, int) V1Rel.key =
        V1Rel.uniqueKey {name = "instId", get = #instId, ordHash = OrdHash.int}
      val outCols = [
        V1Rel.Col.int ("instId", #instId),
        V1Rel.Col.string ("rating", #rating),
        V1Rel.Col.string ("weight", #weight),
        V1Rel.Col.real ("spreadBall", #spreadBall),
        V1Rel.Col.date ("maturity", #maturity),
        V1Rel.Col.string ("termStr", #termStr),
        V1Rel.Col.bool ("investmentGrade", #investmentGrade)
      ]
      val joined = V1Rel.equijoin {
        leftKey = instRatingKey,
        rightKey = metaKey,
        spec = V1Rel.spec {
          name = SOME UcContract.uc08Domains,
          policy = defaultPolicy,
          keys = [V1Rel.anyKey outKey],
          rowEqual = NONE,
          columns = outCols,
          fds = []
        },
        combine = fn (inst, meta) => {
          instId = #instId inst,
          rating = UcData.creditRatingToString (#rating inst),
          weight = Rational.toString (#weight inst),
          spreadBall = RealBall.toReal (#spreadBall inst),
          maturity = #maturity inst,
          termStr = UcData.showTerm (#ruleTerm inst),
          investmentGrade = #investmentGrade meta
        }
      } (filteredInst, metaRel)
      val ordOut = V1Window.orderBy (fn (a, b) => Int.compare (#instId a, #instId b)) joined
    in
      [V1Window.toCanonical {workload = UcContract.uc08Domains} ordOut]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  fun runUc10 () : ParityHarness.table list =
    let
      val univ = FdSet.setFromList UcData.uc10Attrs
      val fds = UcData.uc10TargetFds

      val zipCl = FdSet.closure (fds, FdSet.setFromList ["zip"])
      val c1 = FdSet.setEqual (zipCl, FdSet.setFromList ["zip", "city", "state"])

      val keepProj = FdSet.setFromList ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"]
      val projFds = FdSet.propagateProject {universe = univ, keep = keepProj, fds = fds}
      val candKeys = FdSet.candidateKeys {universe = keepProj, fds = projFds, maxKeys = 16}
      val expKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val c2 = List.exists (fn k => FdSet.setEqual (k, expKey)) candKeys

      val c3 = not (FdSet.isBcnf {universe = univ, fds = fds})

      val zipUniv = FdSet.setFromList ["zip", "city", "state"]
      val zipFds = FdSet.propagateProject {universe = univ, keep = zipUniv, fds = fds}
      val c4 = FdSet.isBcnf {universe = zipUniv, fds = zipFds}

      val c5 = not (Option.isSome (FdSet.verifyOnRows {fds = fds, get = UcData.uc10GetAttr} UcData.uc10ValidRows))
      val c6 = Option.isSome (FdSet.verifyOnRows {fds = fds, get = UcData.uc10GetAttr} UcData.uc10ViolatingRows)

      type fd_row = {checkName : string, passed : bool, detail : string}
      val fdKey : (fd_row, string) V1Rel.key =
        V1Rel.uniqueKey {name = "checkName", get = #checkName, ordHash = OrdHash.string}
      val fdRel = V1Rel.fromList (V1Rel.spec {
        name = SOME UcContract.uc10Fd,
        policy = defaultPolicy,
        keys = [V1Rel.anyKey fdKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.string ("checkName", #checkName),
          V1Rel.Col.bool ("passed", #passed),
          V1Rel.Col.string ("detail", #detail)
        ],
        fds = [(["checkName"], ["passed", "detail"])]
      }) [
        {checkName = "closure_zip", passed = c1, detail = "zip+={zip,city,state}"},
        {checkName = "project_key_synth", passed = c2, detail = "key={zip,dept,empId,course,room}"},
        {checkName = "bcnf_full_false", passed = c3, detail = "full_is_bcnf=false"},
        {checkName = "bcnf_zip_true", passed = c4, detail = "zip_is_bcnf=true"},
        {checkName = "verify_valid_none", passed = c5, detail = "valid_violations=0"},
        {checkName = "verify_violating_some", passed = c6, detail = "violating_detected=true"}
      ]

      val fullKey : (UcData.uc10_row, (string * string) * (int * string * string)) V1Rel.key =
        V1Rel.uniqueKey {
          name = "full_pk",
          get = fn r => ((#zip r, #dept r), (#empId r, #course r, #room r)),
          ordHash = OrdHash.pair (
            OrdHash.pair (OrdHash.string, OrdHash.string),
            OrdHash.triple (OrdHash.int, OrdHash.string, OrdHash.string))
        }
      val fullRel = V1Rel.fromList (V1Rel.simpleSpec {
        policy = defaultPolicy, primary = V1Rel.anyKey fullKey, rowEqual = NONE
      }) UcData.uc10ValidRows

      type bcnf_row = {
        zip : string, city : string, state : string, dept : string, empId : int, salary : real
      }
      val bcnfKey : (bcnf_row, string * string * int) V1Rel.key =
        V1Rel.uniqueKey {
          name = "zip_dept_emp",
          get = fn r => (#zip r, #dept r, #empId r),
          ordHash = OrdHash.triple (OrdHash.string, OrdHash.string, OrdHash.int)
        }
      val bcnfRel = V1Rel.project {
        spec = V1Rel.spec {
          name = SOME UcContract.uc10Bcnf,
          policy = defaultPolicy,
          keys = [V1Rel.anyKey bcnfKey],
          rowEqual = SOME (fn (a, b) =>
            #zip a = #zip b andalso #city a = #city b andalso #state a = #state b andalso
            #dept a = #dept b andalso #empId a = #empId b andalso realEq (#salary a, #salary b)),
          columns = [
            V1Rel.Col.string ("zip", #zip),
            V1Rel.Col.string ("city", #city),
            V1Rel.Col.string ("state", #state),
            V1Rel.Col.string ("dept", #dept),
            V1Rel.Col.int ("empId", #empId),
            V1Rel.Col.real ("salary", #salary)
          ],
          fds = [(["zip"], ["city", "state"]), (["dept", "empId"], ["salary"])]
        },
        map = fn r => {
          zip = #zip r, city = #city r, state = #state r,
          dept = #dept r, empId = #empId r, salary = #salary r
        }
      } fullRel
    in
      [
        V1Rel.toCanonical {workload = UcContract.uc10Fd} fdRel,
        V1Rel.toCanonical {workload = UcContract.uc10Bcnf} bcnfRel
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & Database-Backed Pushdown      *)
  (* ================================================================ *)

  fun runUc12 () : ParityHarness.table list * UcContract.pushdown_telemetry list =
    let
      val pol = V1Rel.EagerHash

      (* UC12a *)
      val r12aKey : (UcData.uc12a_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int}
      val r12aSpec = V1Rel.spec {
        name = SOME "uc12a_rows",
        policy = pol,
        keys = [V1Rel.anyKey r12aKey],
        rowEqual = NONE,
        columns = [
          V1Rel.Col.int ("id", #id),
          V1Rel.Col.int ("bucket", #bucket),
          V1Rel.Col.string ("code", #code),
          V1Rel.Col.real ("valReal", #valReal)
        ],
        fds = [(["id"], ["bucket", "code", "valReal"])]
      }
      val src12a = V1Rel.fromList r12aSpec (UcData.uc12aDataset 20000)
      val loaded12a = Sqlite.withMemory (fn db =>
        let
          val () = V1Rel.toSqliteAuto db {table = "uc12a", dropIfExists = true} src12a
        in
          V1Rel.fromSqlite {
            db = db,
            sql = "SELECT id, bucket, code, valReal FROM uc12a",
            params = [],
            spec = r12aSpec,
            parseRow = fn row => {
              id = Sqlite.colInt (row, 0),
              bucket = Sqlite.colInt (row, 1),
              code = Sqlite.colText (row, 2),
              valReal = Sqlite.colReal (row, 3)
            },
            counter = NONE
          }
        end)
      val filt12a = V1Rel.select (fn r => #id r mod 2 = 0) loaded12a

      type uc12a_out = {bucket : int, rowCount : int, totalVal : real}
      val out12aKey : (uc12a_out, int) V1Rel.key =
        V1Rel.uniqueKey {name = "bucket", get = #bucket, ordHash = OrdHash.int}
      val agg12a = V1Rel.groupBy {
        get = #bucket,
        ordHash = OrdHash.int,
        spec = V1Rel.spec {
          name = SOME UcContract.uc12aRoundtrip,
          policy = defaultPolicy,
          keys = [V1Rel.anyKey out12aKey],
          rowEqual = NONE,
          columns = [
            V1Rel.Col.int ("bucket", #bucket),
            V1Rel.Col.int ("rowCount", #rowCount),
            V1Rel.Col.real ("totalVal", #totalVal)
          ],
          fds = [(["bucket"], ["rowCount", "totalVal"])]
        },
        build = fn (b, rs) => {
          bucket = b,
          rowCount = V1Rel.Agg.run V1Rel.Agg.count rs,
          totalVal = V1Rel.Agg.run (V1Rel.Agg.sumReal #valReal) rs
        }
      } filt12a
      val tbl12a = V1Rel.toCanonical {workload = UcContract.uc12aRoundtrip} agg12a

      (* UC12b *)
      val dbPath = "/tmp/rune_uc12b_v1.sqlite"
      val info = UcData.buildUc12bDb dbPath
      val totalDbRows = #nFacts info + #nDims info

      type dim_row = {dim_id : int, region : string, dim_cat : string, weight : real}
      type fact_row = {fact_id : int, dim_id : int, amount : real, qty : int, tag : string}
      type joined_row = {fact_id : int, region : string, amount : real, weight : real}
      type uc12b_out = {region : string, n_facts : int, total_amt : real}

      val dimKey : (dim_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "dim_id", get = #dim_id, ordHash = OrdHash.int}
      val dimSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey dimKey, rowEqual = NONE}

      val factKey : (fact_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "fact_id", get = #fact_id, ordHash = OrdHash.int}
      val factDimKey : (fact_row, int) V1Rel.key =
        V1Rel.secondaryKey {name = "dim_id", unique = false, get = #dim_id, ordHash = OrdHash.int}
      val factSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey factKey, rowEqual = NONE}

      val jKey : (joined_row, int) V1Rel.key =
        V1Rel.uniqueKey {name = "fact_id", get = #fact_id, ordHash = OrdHash.int}
      val jSpec = V1Rel.simpleSpec {policy = pol, primary = V1Rel.anyKey jKey, rowEqual = NONE}

      val out12bKey : (uc12b_out, string) V1Rel.key =
        V1Rel.uniqueKey {name = "region", get = #region, ordHash = OrdHash.string}
      val out12bCols = [
        V1Rel.Col.string ("region", #region),
        V1Rel.Col.int ("n_facts", #n_facts),
        V1Rel.Col.real ("total_amt", #total_amt)
      ]
      val out12bSpec = V1Rel.spec {
        name = SOME "uc12b_out",
        policy = pol,
        keys = [V1Rel.anyKey out12bKey],
        rowEqual = NONE,
        columns = out12bCols,
        fds = [(["region"], ["n_facts", "total_amt"])]
      }

      fun run12bQuery (factPred : fact_row -> bool) : uc12b_out V1Window.ordered * int =
        Sqlite.withDb dbPath (fn db =>
          let
            val cnt = SqliteBridge.newCounter ()
            val dims = V1Rel.fromSqlite {
              db = db,
              sql = "SELECT dim_id, region, dim_cat, weight FROM dims",
              params = [],
              spec = dimSpec,
              parseRow = fn row => {
                dim_id = Sqlite.colInt (row, 0),
                region = Sqlite.colText (row, 1),
                dim_cat = Sqlite.colText (row, 2),
                weight = Sqlite.colReal (row, 3)
              },
              counter = SOME cnt
            }
            val facts = V1Rel.fromSqlite {
              db = db,
              sql = "SELECT fact_id, dim_id, amount, qty, tag FROM facts",
              params = [],
              spec = factSpec,
              parseRow = fn row => {
                fact_id = Sqlite.colInt (row, 0),
                dim_id = Sqlite.colInt (row, 1),
                amount = Sqlite.colReal (row, 2),
                qty = Sqlite.colInt (row, 3),
                tag = Sqlite.colText (row, 4)
              },
              counter = SOME cnt
            }
            val fetched = SqliteBridge.fetchedRows cnt
            val dimsFilt = V1Rel.select (fn d => #dim_cat d = "Hardware") dims
            val factsFilt = V1Rel.select factPred facts
            val joined = V1Rel.equijoin {
              leftKey = factDimKey,
              rightKey = dimKey,
              spec = jSpec,
              combine = fn (f, d) => {
                fact_id = #fact_id f,
                region = #region d,
                amount = #amount f,
                weight = #weight d
              }
            } (factsFilt, dimsFilt)
            val grouped = V1Rel.groupBy {
              get = #region,
              ordHash = OrdHash.string,
              spec = out12bSpec,
              build = fn (reg, rs) => {
                region = reg,
                n_facts = V1Rel.Agg.run V1Rel.Agg.count rs,
                total_amt = V1Rel.Agg.run (V1Rel.Agg.sumReal (fn r => #amount r * #weight r)) rs
              }
            } joined
            val ordered = V1Window.head 10 (V1Window.orderBy (fn (a, b) =>
              case realCmp (#total_amt b, #total_amt a) of
                EQUAL => String.compare (#region a, #region b)
              | ord => ord) grouped)
          in
            (ordered, fetched)
          end)

      val (pushOrd, fetchedPush) = run12bQuery (fn f => #amount f > 50.0)
      val (hybOrd, fetchedHyb) = run12bQuery (fn f =>
        #amount f > 50.0 andalso (#tag f = "A" orelse Real.round (#amount f) mod 3 = 0))
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())

      val telePush : UcContract.pushdown_telemetry = {
        variant = variantName,
        workload = UcContract.uc12bPushdown,
        totalDbRows = totalDbRows,
        fetchedRows = fetchedPush,
        pushedDown = false,
        notes = "eager V1Rel.fromSqlite fetches all 100000 facts + 500 dims before SML select/equijoin/groupBy/orderBy/head"
      }
      val teleHyb : UcContract.pushdown_telemetry = {
        variant = variantName,
        workload = UcContract.uc12bHybrid,
        totalDbRows = totalDbRows,
        fetchedRows = fetchedHyb,
        pushedDown = false,
        notes = "eager V1Rel.fromSqlite fetches all 100000 facts + 500 dims before hybrid SML UDF filter"
      }
    in
      (
        [
          tbl12a,
          V1Window.toCanonical {workload = UcContract.uc12bPushdown} pushOrd,
          V1Window.toCanonical {workload = UcContract.uc12bHybrid} hybOrd
        ],
        [telePush, teleHyb]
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
      val (uc12, pushdowns) = runUc12 ()
      val allTables = uc1 @ uc2 @ uc3 @ uc4 @ uc5 @ uc6 @ uc7 @ uc8 @ uc10 @ uc12
      val paired = List.map (fn t => (#workload t, t)) allTables
    in
      {
        result = {variant = variantName, tables = paired},
        skipped = [],
        pushdowns = pushdowns
      }
    end

  fun run () : ParityHarness.table list =
    List.map #2 (#tables (#result (report ())))
end
