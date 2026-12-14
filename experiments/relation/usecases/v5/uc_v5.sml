(* UC1-UC8, UC10, UC12a, UC12b canonical workload suite for V5 (WCOJ / Leapfrog Triejoin & Datalog). *)
structure UcV5 =
struct
  val variantName = "V5"

  fun i2c (n : int) : V5.cell = V5.CInt (IntInf.fromInt n)
  fun c2i (V5.CInt n) : int = IntInf.toInt n
    | c2i c = raise Fail ("UcV5: expected CInt, got " ^ V5.showCell c)
  fun c2r (V5.CReal x) : real = x
    | c2r (V5.CInt n) : real = Real.fromLargeInt n
    | c2r c = raise Fail ("UcV5: expected CReal, got " ^ V5.showCell c)
  fun c2s (V5.CStr s) : string = s
    | c2s c = raise Fail ("UcV5: expected CStr, got " ^ V5.showCell c)
  fun c2b (V5.CBool b) : bool = b
    | c2b c = raise Fail ("UcV5: expected CBool, got " ^ V5.showCell c)
  fun c2d (V5.CDate d) : int = d
    | c2d c = raise Fail ("UcV5: expected CDate, got " ^ V5.showCell c)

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

  fun makeTable (workload : string, rel : 'r V5.rel) : string * ParityHarness.table =
    let
      val raw = V5.toCanonical {workload = workload} rel
      val tbl = ParityHarness.canonicalize raw
    in
      (workload, tbl)
    end

  fun makeOrderedTable (workload : string, ord : 'r V5.ordered) : string * ParityHarness.table =
    let
      val raw = V5.orderedToCanonical {workload = workload} ord
      val tbl = ParityHarness.canonicalize raw
    in
      (workload, tbl)
    end

  (* ================================================================ *)
  (* UC1: Classic Relational Algebra & Division                       *)
  (* ================================================================ *)

  fun runUc1 () : (string * ParityHarness.table) list =
    let
      val deptCodec : UcData.uc1_dept V5.codec = {
        columns = [("deptId", "int"), ("deptName", "string"), ("budget", "real")],
        encode = fn d => [i2c (#deptId d), V5.CStr (#deptName d), V5.CReal (#budget d)],
        decode = fn [a, b, c] => {deptId = c2i a, deptName = c2s b, budget = c2r c}
                  | _ => raise Fail "UcV5: bad uc1_dept"
      }
      val empCodec : UcData.uc1_emp V5.codec = {
        columns = [("empId", "int"), ("empName", "string"), ("deptId", "int"),
                   ("salary", "real"), ("active", "bool")],
        encode = fn e => [i2c (#empId e), V5.CStr (#empName e), i2c (#deptId e),
                          V5.CReal (#salary e), V5.CBool (#active e)],
        decode = fn [a, b, c, d, e] =>
                      {empId = c2i a, empName = c2s b, deptId = c2i c,
                       salary = c2r d, active = c2b e}
                  | _ => raise Fail "UcV5: bad uc1_emp"
      }
      val assignCodec : UcData.uc1_assign V5.codec = {
        columns = [("empId", "int"), ("projId", "int"), ("hours", "int")],
        encode = fn a => [i2c (#empId a), i2c (#projId a), i2c (#hours a)],
        decode = fn [a, b, c] => {empId = c2i a, projId = c2i b, hours = c2i c}
                  | _ => raise Fail "UcV5: bad uc1_assign"
      }
      val projKeyCodec : UcData.uc1_proj_key V5.codec = {
        columns = [("projId", "int")],
        encode = fn p => [i2c (#projId p)],
        decode = fn [a] => {projId = c2i a}
                  | _ => raise Fail "UcV5: bad uc1_proj_key"
      }
      val skillCodec : UcData.uc1_skill V5.codec = {
        columns = [("empId", "int"), ("tag", "string")],
        encode = fn s => [i2c (#empId s), V5.CStr (#tag s)],
        decode = fn [a, b] => {empId = c2i a, tag = c2s b}
                  | _ => raise Fail "UcV5: bad uc1_skill"
      }

      val depts = V5.fromList {codec = deptCodec, keys = [["deptId"]], nanPolicy = V5.TotalOrder}
        UcData.uc1Depts
      val emps = V5.fromList {codec = empCodec, keys = [["empId"]], nanPolicy = V5.TotalOrder}
        UcData.uc1Emps
      val assigns = V5.fromList {codec = assignCodec, keys = [["empId", "projId"]], nanPolicy = V5.TotalOrder}
        UcData.uc1Assignments
      val engProjs = V5.fromList {codec = projKeyCodec, keys = [["projId"]], nanPolicy = V5.TotalOrder}
        UcData.uc1EngProjects
      val teamA = V5.fromList {codec = skillCodec, keys = [["empId", "tag"]], nanPolicy = V5.TotalOrder}
        UcData.uc1SkillTeamA
      val teamB = V5.fromList {codec = skillCodec, keys = [["empId", "tag"]], nanPolicy = V5.TotalOrder}
        UcData.uc1SkillTeamB

      (* uc01_ra *)
      val activeEmps = V5.select (fn e => #active e) emps
      val empDept = V5.naturalJoinWith {
        codec = V5.rowCodec [("empId", "int"), ("empName", "string"),
                             ("deptName", "string"), ("salary", "real"), ("budget", "real")],
        combine = fn (e, d) => [i2c (#empId e), V5.CStr (#empName e),
                                V5.CStr (#deptName d), V5.CReal (#salary e),
                                V5.CReal (#budget d)],
        keys = [["empId"]]
      } (activeEmps, depts)
      val raExtended = V5.extendCol (("totalComp", "real"), fn row =>
        V5.CReal (c2r (List.nth (row, 3)) + 0.01 * c2r (List.nth (row, 4)))) empDept
      val uc01RaRel = V5.projectCols ["empId", "empName", "deptName", "totalComp"] raExtended

      (* uc01_semijoin *)
      val uc01SemiRel = V5.projectCols ["empId", "empName"]
        (V5.semijoin {leftCols = ["empId"], rightCols = ["empId"]} (emps, assigns))

      (* uc01_antijoin *)
      val uc01AntiRel = V5.projectCols ["empId", "empName"]
        (V5.antijoin {leftCols = ["empId"], rightCols = ["empId"]} (emps, assigns))

      (* uc01_setops: symmetric difference *)
      val uc01SetRel =
        V5.difference (V5.union (teamA, teamB), V5.intersect (teamA, teamB))

      (* uc01_divide *)
      val assignProj = V5.projectCols ["empId", "projId"] assigns
      val divEmps = V5.divide (assignProj, engProjs)
      val uc01DivRel = V5.projectCols ["empId", "empName"]
        (V5.naturalJoin (divEmps, emps))
    in
      [
        makeTable (UcContract.uc01Ra, uc01RaRel),
        makeTable (UcContract.uc01Semijoin, uc01SemiRel),
        makeTable (UcContract.uc01Antijoin, uc01AntiRel),
        makeTable (UcContract.uc01SetOps, uc01SetRel),
        makeTable (UcContract.uc01Divide, uc01DivRel)
      ]
    end

  (* ================================================================ *)
  (* UC2: TPC-H Analytical Subset (Q1, Q3, Q5, Q9, Q21)               *)
  (* ================================================================ *)

  fun runUc2 () : (string * ParityHarness.table) list =
    let
      val d = UcData.tpchDefault
      val p = UcData.tpchParams

      val regCodec : UcData.tpch_region V5.codec = {
        columns = [("r_regionkey", "int"), ("r_name", "string")],
        encode = fn r => [i2c (#r_regionkey r), V5.CStr (#r_name r)],
        decode = fn [a, b] => {r_regionkey = c2i a, r_name = c2s b}
                  | _ => raise Fail "UcV5: bad region"
      }
      val natCodec : UcData.tpch_nation V5.codec = {
        columns = [("n_nationkey", "int"), ("n_name", "string"), ("n_regionkey", "int")],
        encode = fn n => [i2c (#n_nationkey n), V5.CStr (#n_name n), i2c (#n_regionkey n)],
        decode = fn [a, b, c] => {n_nationkey = c2i a, n_name = c2s b, n_regionkey = c2i c}
                  | _ => raise Fail "UcV5: bad nation"
      }
      val supCodec : UcData.tpch_supplier V5.codec = {
        columns = [("s_suppkey", "int"), ("s_name", "string"),
                   ("s_nationkey", "int"), ("s_acctbal", "real")],
        encode = fn s => [i2c (#s_suppkey s), V5.CStr (#s_name s),
                          i2c (#s_nationkey s), V5.CReal (#s_acctbal s)],
        decode = fn [a, b, c, d] => {s_suppkey = c2i a, s_name = c2s b,
                                     s_nationkey = c2i c, s_acctbal = c2r d}
                  | _ => raise Fail "UcV5: bad supplier"
      }
      val custCodec : UcData.tpch_customer V5.codec = {
        columns = [("c_custkey", "int"), ("c_name", "string"),
                   ("c_nationkey", "int"), ("c_mktsegment", "string"), ("c_acctbal", "real")],
        encode = fn c => [i2c (#c_custkey c), V5.CStr (#c_name c), i2c (#c_nationkey c),
                          V5.CStr (#c_mktsegment c), V5.CReal (#c_acctbal c)],
        decode = fn [a, b, c, d, e] =>
                      {c_custkey = c2i a, c_name = c2s b, c_nationkey = c2i c,
                       c_mktsegment = c2s d, c_acctbal = c2r e}
                  | _ => raise Fail "UcV5: bad customer"
      }
      val partCodec : UcData.tpch_part V5.codec = {
        columns = [("p_partkey", "int"), ("p_name", "string"), ("p_type", "string"),
                   ("p_size", "int"), ("p_retailprice", "real")],
        encode = fn pt => [i2c (#p_partkey pt), V5.CStr (#p_name pt), V5.CStr (#p_type pt),
                           i2c (#p_size pt), V5.CReal (#p_retailprice pt)],
        decode = fn [a, b, c, d, e] =>
                      {p_partkey = c2i a, p_name = c2s b, p_type = c2s c,
                       p_size = c2i d, p_retailprice = c2r e}
                  | _ => raise Fail "UcV5: bad part"
      }
      val psCodec : UcData.tpch_partsupp V5.codec = {
        columns = [("ps_partkey", "int"), ("ps_suppkey", "int"),
                   ("ps_availqty", "int"), ("ps_supplycost", "real")],
        encode = fn ps => [i2c (#ps_partkey ps), i2c (#ps_suppkey ps),
                           i2c (#ps_availqty ps), V5.CReal (#ps_supplycost ps)],
        decode = fn [a, b, c, d] =>
                      {ps_partkey = c2i a, ps_suppkey = c2i b,
                       ps_availqty = c2i c, ps_supplycost = c2r d}
                  | _ => raise Fail "UcV5: bad partsupp"
      }
      val ordCodec : UcData.tpch_order V5.codec = {
        columns = [("o_orderkey", "int"), ("o_custkey", "int"), ("o_orderstatus", "string"),
                   ("o_totalprice", "real"), ("o_orderdate", "date"), ("o_shippriority", "int")],
        encode = fn o1 => [i2c (#o_orderkey o1), i2c (#o_custkey o1), V5.CStr (#o_orderstatus o1),
                           V5.CReal (#o_totalprice o1),
                           V5.CDate (CivilDate.toRataDie (#o_orderdate o1)),
                           i2c (#o_shippriority o1)],
        decode = fn [a, b, c, d, e, f] =>
                      {o_orderkey = c2i a, o_custkey = c2i b, o_orderstatus = c2s c,
                       o_totalprice = c2r d, o_orderdate = CivilDate.fromRataDie (c2d e),
                       o_shippriority = c2i f}
                  | _ => raise Fail "UcV5: bad order"
      }
      val lineCodec : UcData.tpch_lineitem V5.codec = {
        columns = [
          ("l_orderkey", "int"), ("l_partkey", "int"), ("l_suppkey", "int"),
          ("l_linenumber", "int"), ("l_quantity", "real"), ("l_extendedprice", "real"),
          ("l_discount", "real"), ("l_tax", "real"), ("l_returnflag", "string"),
          ("l_linestatus", "string"), ("l_shipdate", "date"),
          ("l_commitdate", "date"), ("l_receiptdate", "date")
        ],
        encode = fn l => [
          i2c (#l_orderkey l), i2c (#l_partkey l), i2c (#l_suppkey l),
          i2c (#l_linenumber l), V5.CReal (#l_quantity l), V5.CReal (#l_extendedprice l),
          V5.CReal (#l_discount l), V5.CReal (#l_tax l), V5.CStr (#l_returnflag l),
          V5.CStr (#l_linestatus l), V5.CDate (CivilDate.toRataDie (#l_shipdate l)),
          V5.CDate (CivilDate.toRataDie (#l_commitdate l)),
          V5.CDate (CivilDate.toRataDie (#l_receiptdate l))
        ],
        decode = fn [a, b, c, dd, e, f, g, h, i, j, k, m, n] => {
          l_orderkey = c2i a, l_partkey = c2i b, l_suppkey = c2i c,
          l_linenumber = c2i dd, l_quantity = c2r e, l_extendedprice = c2r f,
          l_discount = c2r g, l_tax = c2r h, l_returnflag = c2s i,
          l_linestatus = c2s j, l_shipdate = CivilDate.fromRataDie (c2d k),
          l_commitdate = CivilDate.fromRataDie (c2d m),
          l_receiptdate = CivilDate.fromRataDie (c2d n)
        } | _ => raise Fail "UcV5: bad lineitem"
      }

      val regions = V5.fromList {codec = regCodec, keys = [["r_regionkey"]], nanPolicy = V5.TotalOrder} (#regions d)
      val nations = V5.fromList {codec = natCodec, keys = [["n_nationkey"]], nanPolicy = V5.TotalOrder} (#nations d)
      val suppliers = V5.fromList {codec = supCodec, keys = [["s_suppkey"]], nanPolicy = V5.TotalOrder} (#suppliers d)
      val customers = V5.fromList {codec = custCodec, keys = [["c_custkey"]], nanPolicy = V5.TotalOrder} (#customers d)
      val parts = V5.fromList {codec = partCodec, keys = [["p_partkey"]], nanPolicy = V5.TotalOrder} (#parts d)
      val partsupps = V5.fromList {codec = psCodec, keys = [["ps_partkey", "ps_suppkey"]], nanPolicy = V5.TotalOrder} (#partsupps d)
      val orders = V5.fromList {codec = ordCodec, keys = [["o_orderkey"]], nanPolicy = V5.TotalOrder} (#orders d)
      val lineitems = V5.fromList {codec = lineCodec, keys = [["l_orderkey", "l_linenumber"]], nanPolicy = V5.TotalOrder} (#lineitems d)

      (* ---- uc02_q1 ---- *)
      val q1Filtered = V5.select (fn l =>
        CivilDate.compare (#l_shipdate l, #q1MaxShipDate p) <> GREATER) lineitems
      val q1Ext = V5.extend {
        newCols = [("disc_price", "real"), ("charge", "real")],
        codec = V5.rowCodec [
          ("l_orderkey", "int"), ("l_linenumber", "int"),
          ("l_returnflag", "string"), ("l_linestatus", "string"),
          ("l_quantity", "real"), ("l_extendedprice", "real"), ("l_discount", "real"),
          ("disc_price", "real"), ("charge", "real")
        ],
        mapRow = fn l =>
          let
            val dp = #l_extendedprice l * (1.0 - #l_discount l)
            val ch = dp * (1.0 + #l_tax l)
          in
            [i2c (#l_orderkey l), i2c (#l_linenumber l),
             V5.CStr (#l_returnflag l), V5.CStr (#l_linestatus l),
             V5.CReal (#l_quantity l), V5.CReal (#l_extendedprice l),
             V5.CReal (#l_discount l), V5.CReal dp, V5.CReal ch]
          end,
        keys = [["l_orderkey", "l_linenumber"]]
      } q1Filtered
      val q1Grouped = V5.groupByAggs ["l_returnflag", "l_linestatus"] [
        ("sum_qty", V5.AggSum "l_quantity"),
        ("sum_base_price", V5.AggSum "l_extendedprice"),
        ("sum_disc_price", V5.AggSum "disc_price"),
        ("sum_charge", V5.AggSum "charge"),
        ("avg_qty", V5.AggMean "l_quantity"),
        ("avg_price", V5.AggMean "l_extendedprice"),
        ("avg_disc", V5.AggMean "l_discount"),
        ("count_order", V5.AggCount)
      ] q1Ext
      val q1Ordered = V5.orderByCols [("l_returnflag", true), ("l_linestatus", true)] q1Grouped

      (* ---- uc02_q3 ---- *)
      val q3Cust = V5.select (fn c => #c_mktsegment c = #q3Segment p) customers
      val q3Ord = V5.select (fn o1 => CivilDate.compare (#o_orderdate o1, #q3Date p) = LESS) orders
      val q3Line = V5.select (fn l => CivilDate.compare (#l_shipdate l, #q3Date p) = GREATER) lineitems
      val q3CustOrd = V5.equijoin {
        leftCols = ["c_custkey"], rightCols = ["o_custkey"],
        codec = V5.rowCodec [("o_orderkey", "int"), ("o_orderdate", "date"), ("o_shippriority", "int")],
        combine = fn (_, o1) => [
          i2c (#o_orderkey o1),
          V5.CDate (CivilDate.toRataDie (#o_orderdate o1)),
          i2c (#o_shippriority o1)
        ],
        keys = [["o_orderkey"]]
      } (q3Cust, q3Ord)
      val q3Joined = V5.equijoin {
        leftCols = ["o_orderkey"], rightCols = ["l_orderkey"],
        codec = V5.rowCodec [
          ("l_orderkey", "int"), ("l_linenumber", "int"),
          ("o_orderdate", "date"), ("o_shippriority", "int"), ("disc_price", "real")
        ],
        combine = fn (ordRow, l) => [
          i2c (#l_orderkey l), i2c (#l_linenumber l),
          List.nth (ordRow, 1), List.nth (ordRow, 2),
          V5.CReal (#l_extendedprice l * (1.0 - #l_discount l))
        ],
        keys = [["l_orderkey", "l_linenumber"]]
      } (q3CustOrd, q3Line)
      val q3Grouped = V5.groupByAggs ["l_orderkey", "o_orderdate", "o_shippriority"]
        [("revenue", V5.AggSum "disc_price")] q3Joined
      val q3Proj = V5.projectCols ["l_orderkey", "revenue", "o_orderdate", "o_shippriority"] q3Grouped
      val q3Ordered = V5.head 10
        (V5.orderByCols [("revenue", false), ("o_orderdate", true), ("l_orderkey", true)] q3Proj)

      (* ---- uc02_q5 ---- *)
      val q5Reg = V5.select (fn r => #r_name r = #q5Region p) regions
      val q5RegNat = V5.equijoin {
        leftCols = ["r_regionkey"], rightCols = ["n_regionkey"],
        codec = V5.rowCodec [("n_nationkey", "int"), ("n_name", "string")],
        combine = fn (_, n) => [i2c (#n_nationkey n), V5.CStr (#n_name n)],
        keys = [["n_nationkey"]]
      } (q5Reg, nations)
      val q5CustNat = V5.equijoin {
        leftCols = ["n_nationkey"], rightCols = ["c_nationkey"],
        codec = V5.rowCodec [("c_custkey", "int"), ("n_nationkey", "int"), ("n_name", "string")],
        combine = fn (rn, c) => [i2c (#c_custkey c), List.nth (rn, 0), List.nth (rn, 1)],
        keys = [["c_custkey"]]
      } (q5RegNat, customers)
      val q5OrdFilt = V5.select (fn o1 =>
        CivilDate.compare (#o_orderdate o1, #q5StartDate p) <> LESS andalso
        CivilDate.compare (#o_orderdate o1, #q5EndDate p) = LESS) orders
      val q5OrdCust = V5.equijoin {
        leftCols = ["c_custkey"], rightCols = ["o_custkey"],
        codec = V5.rowCodec [("o_orderkey", "int"), ("n_nationkey", "int"), ("n_name", "string")],
        combine = fn (cn, o1) => [i2c (#o_orderkey o1), List.nth (cn, 1), List.nth (cn, 2)],
        keys = [["o_orderkey"]]
      } (q5CustNat, q5OrdFilt)
      val q5OrdLine = V5.equijoin {
        leftCols = ["o_orderkey"], rightCols = ["l_orderkey"],
        codec = V5.rowCodec [
          ("l_orderkey", "int"), ("l_linenumber", "int"), ("l_suppkey", "int"),
          ("n_nationkey", "int"), ("n_name", "string"), ("disc_price", "real")
        ],
        combine = fn (oc, l) => [
          i2c (#l_orderkey l), i2c (#l_linenumber l), i2c (#l_suppkey l),
          List.nth (oc, 1), List.nth (oc, 2),
          V5.CReal (#l_extendedprice l * (1.0 - #l_discount l))
        ],
        keys = [["l_orderkey", "l_linenumber"]]
      } (q5OrdCust, lineitems)
      val q5Full = V5.equijoin {
        leftCols = ["l_suppkey", "n_nationkey"], rightCols = ["s_suppkey", "s_nationkey"],
        codec = V5.rowCodec [
          ("l_orderkey", "int"), ("l_linenumber", "int"),
          ("n_name", "string"), ("disc_price", "real")
        ],
        combine = fn (ol, _) => [
          List.nth (ol, 0), List.nth (ol, 1), List.nth (ol, 4), List.nth (ol, 5)
        ],
        keys = [["l_orderkey", "l_linenumber"]]
      } (q5OrdLine, suppliers)
      val q5Grouped = V5.groupByAggs ["n_name"] [("revenue", V5.AggSum "disc_price")] q5Full
      val q5Ordered = V5.orderByCols [("revenue", false), ("n_name", true)] q5Grouped

      (* ---- uc02_q9 ---- *)
      val q9Part = V5.select (fn pt => containsSubstr (#q9PartSubstr p, #p_name pt)) parts
      val q9PartPs = V5.equijoin {
        leftCols = ["p_partkey"], rightCols = ["ps_partkey"],
        codec = V5.rowCodec [("ps_partkey", "int"), ("ps_suppkey", "int"), ("ps_supplycost", "real")],
        combine = fn (_, ps) => [i2c (#ps_partkey ps), i2c (#ps_suppkey ps), V5.CReal (#ps_supplycost ps)],
        keys = [["ps_partkey", "ps_suppkey"]]
      } (q9Part, partsupps)
      val q9SupNat = V5.equijoin {
        leftCols = ["s_nationkey"], rightCols = ["n_nationkey"],
        codec = V5.rowCodec [("s_suppkey", "int"), ("nation", "string")],
        combine = fn (s, n) => [i2c (#s_suppkey s), V5.CStr (#n_name n)],
        keys = [["s_suppkey"]]
      } (suppliers, nations)
      val q9PsSupNat = V5.equijoin {
        leftCols = ["ps_suppkey"], rightCols = ["s_suppkey"],
        codec = V5.rowCodec [
          ("ps_partkey", "int"), ("ps_suppkey", "int"),
          ("ps_supplycost", "real"), ("nation", "string")
        ],
        combine = fn (ps, sn) => [
          List.nth (ps, 0), List.nth (ps, 1), List.nth (ps, 2), List.nth (sn, 1)
        ],
        keys = [["ps_partkey", "ps_suppkey"]]
      } (q9PartPs, q9SupNat)
      val q9WithLine = V5.equijoin {
        leftCols = ["ps_partkey", "ps_suppkey"], rightCols = ["l_partkey", "l_suppkey"],
        codec = V5.rowCodec [
          ("l_orderkey", "int"), ("l_linenumber", "int"), ("nation", "string"),
          ("l_extendedprice", "real"), ("l_discount", "real"),
          ("ps_supplycost", "real"), ("l_quantity", "real")
        ],
        combine = fn (psn, l) => [
          i2c (#l_orderkey l), i2c (#l_linenumber l), List.nth (psn, 3),
          V5.CReal (#l_extendedprice l), V5.CReal (#l_discount l),
          List.nth (psn, 2), V5.CReal (#l_quantity l)
        ],
        keys = [["l_orderkey", "l_linenumber"]]
      } (q9PsSupNat, lineitems)
      val q9WithOrd = V5.equijoin {
        leftCols = ["l_orderkey"], rightCols = ["o_orderkey"],
        codec = V5.rowCodec [
          ("l_orderkey", "int"), ("l_linenumber", "int"),
          ("nation", "string"), ("o_year", "int"), ("amount", "real")
        ],
        combine = fn (wl, o1) =>
          let
            val ext = c2r (List.nth (wl, 3))
            val disc = c2r (List.nth (wl, 4))
            val cost = c2r (List.nth (wl, 5))
            val qty = c2r (List.nth (wl, 6))
            val amt = ext * (1.0 - disc) - cost * qty
          in
            [List.nth (wl, 0), List.nth (wl, 1), List.nth (wl, 2),
             i2c (#year (CivilDate.toYmd (#o_orderdate o1))), V5.CReal amt]
          end,
        keys = [["l_orderkey", "l_linenumber"]]
      } (q9WithLine, orders)
      val q9Grouped = V5.groupByAggs ["nation", "o_year"] [("sum_profit", V5.AggSum "amount")] q9WithOrd
      val q9Ordered = V5.orderByCols [("nation", true), ("o_year", false)] q9Grouped

      (* ---- uc02_q21 ---- *)
      val q21Nat = V5.select (fn n => #n_name n = #q21Nation p) nations
      val q21Sup = V5.equijoin {
        leftCols = ["n_nationkey"], rightCols = ["s_nationkey"],
        codec = V5.rowCodec [("s_suppkey", "int"), ("s_name", "string")],
        combine = fn (_, s) => [i2c (#s_suppkey s), V5.CStr (#s_name s)],
        keys = [["s_suppkey"]]
      } (q21Nat, suppliers)
      val q21Ord = V5.select (fn o1 => #o_orderstatus o1 = "F") orders
      val q21Late = V5.select (fn l =>
        CivilDate.compare (#l_receiptdate l, #l_commitdate l) = GREATER) lineitems
      val q21SupLine = V5.equijoin {
        leftCols = ["s_suppkey"], rightCols = ["l_suppkey"],
        codec = V5.rowCodec [("l_orderkey", "int"), ("l_linenumber", "int"), ("s_name", "string")],
        combine = fn (sup, l) => [i2c (#l_orderkey l), i2c (#l_linenumber l), List.nth (sup, 1)],
        keys = [["l_orderkey", "l_linenumber"]]
      } (q21Sup, q21Late)
      val q21Cand = V5.equijoin {
        leftCols = ["l_orderkey"], rightCols = ["o_orderkey"],
        codec = V5.rowCodec [("l_orderkey", "int"), ("l_linenumber", "int"), ("s_name", "string")],
        combine = fn (sl, _) => sl,
        keys = [["l_orderkey", "l_linenumber"]]
      } (q21SupLine, q21Ord)

      (* Orders with >= 2 distinct suppliers in lineitem (EXISTS l2 with l2.suppkey <> l1.suppkey) *)
      val ordSupPairs = V5.projectCols ["l_orderkey", "l_suppkey"] lineitems
      val multiSuppOrders = V5.select (fn r => c2i (List.nth (r, 1)) >= 2)
        (V5.groupByAggs ["l_orderkey"] [("nSup", V5.AggCount)] ordSupPairs)

      (* Orders with >= 2 distinct late suppliers (EXISTS l3 late with l3.suppkey <> l1.suppkey) *)
      val lateSupPairs = V5.projectCols ["l_orderkey", "l_suppkey"] q21Late
      val multiLateSuppOrders = V5.select (fn r => c2i (List.nth (r, 1)) >= 2)
        (V5.groupByAggs ["l_orderkey"] [("nLateSup", V5.AggCount)] lateSupPairs)

      val q21Filtered =
        V5.antijoin {leftCols = ["l_orderkey"], rightCols = ["l_orderkey"]}
          (V5.semijoin {leftCols = ["l_orderkey"], rightCols = ["l_orderkey"]}
            (q21Cand, multiSuppOrders),
           multiLateSuppOrders)
      val q21Grouped = V5.groupByAggs ["s_name"] [("numwait", V5.AggCount)] q21Filtered
      val q21Ordered = V5.head 100 (V5.orderByCols [("numwait", false), ("s_name", true)] q21Grouped)
    in
      [
        makeOrderedTable (UcContract.uc02Q1, q1Ordered),
        makeOrderedTable (UcContract.uc02Q3, q3Ordered),
        makeOrderedTable (UcContract.uc02Q5, q5Ordered),
        makeOrderedTable (UcContract.uc02Q9, q9Ordered),
        makeOrderedTable (UcContract.uc02Q21, q21Ordered)
      ]
    end

  (* ================================================================ *)
  (* UC3: OLTP Keyed Lookups, Range Scans & Persistent Snapshots      *)
  (* ================================================================ *)

  fun runUc3 () : (string * ParityHarness.table) list =
    let
      val accCodec : UcData.oltp_account V5.codec = {
        columns = [("accountId", "int"), ("branch", "string"), ("tier", "int"),
                   ("balance", "real"), ("status", "string")],
        encode = fn a => [i2c (#accountId a), V5.CStr (#branch a), i2c (#tier a),
                          V5.CReal (#balance a), V5.CStr (#status a)],
        decode = fn [a, b, c, d, e] =>
                      {accountId = c2i a, branch = c2s b, tier = c2i c,
                       balance = c2r d, status = c2s e}
                  | _ => raise Fail "UcV5: bad oltp_account"
      }
      val r0 = V5.fromList {codec = accCodec, keys = [["accountId"]], nanPolicy = V5.RejectNaN}
        UcData.uc3InitialAccounts
      fun applyOp (UcData.OInsert a, rel) = V5.insert a rel
        | applyOp (UcData.OUpsert a, rel) = V5.upsert a rel
        | applyOp (UcData.ODelete id, rel) = V5.deleteByKey ["accountId"] [i2c id] rel
      val r1 = List.foldl applyOp r0 UcData.uc3Batch

      val {lo, hi} = UcData.uc3RangeBounds
      val ranged = V5.rangeLookup "accountId" (i2c lo, i2c hi) r1
      val rangedNyc = List.filter (fn a => #branch a = UcData.uc3SecondaryBranch) ranged
      val rangedRel = V5.fromList {codec = accCodec, keys = [["accountId"]], nanPolicy = V5.RejectNaN}
        rangedNyc
      val uc03OltpOrd = V5.orderBy (fn (a, b) => Int.compare (#accountId a, #accountId b)) rangedRel

      fun sumBalance rel =
        List.foldl (fn (a, acc) => acc + #balance a) 0.0 (V5.toList rel)
      val probeFound =
        List.foldl (fn (k, cnt) =>
          case V5.lookupOne ["accountId"] [i2c k] r0 of
            SOME _ => cnt + 1
          | NONE => cnt) 0 UcData.uc3ProbeKeys
      val conflictRaised =
        (ignore (V5.insert UcData.uc3ConflictRow r0); false)
        handle V5.KeyConflict _ => true
      val idempOk =
        let val rTmp = V5.insert UcData.uc3IdempotentRow r0
        in V5.size rTmp = V5.size r0 end
      val conflictBit = if conflictRaised andalso idempOk then 1 else 0

      val snapRows = [
        [V5.CStr "before_batch_count", i2c (V5.size r0), V5.CReal (sumBalance r0)],
        [V5.CStr "after_batch_count", i2c (V5.size r1), V5.CReal (sumBalance r1)],
        [V5.CStr "probe_found_count", i2c probeFound, V5.CReal 0.0],
        [V5.CStr "conflict_caught", i2c conflictBit, V5.CReal 0.0]
      ]
      val snapRel = V5.fromRows {
        columns = [("metric", "string"), ("intVal", "int"), ("realVal", "real")],
        keys = [["metric"]],
        nanPolicy = V5.TotalOrder
      } snapRows
    in
      [
        makeOrderedTable (UcContract.uc03Oltp, uc03OltpOrd),
        makeTable (UcContract.uc03Snapshot, snapRel)
      ]
    end

  (* ================================================================ *)
  (* UC4: Pandas Messy ETL, Reshaping & Missing Data                  *)
  (* ================================================================ *)

  fun runUc4 () : (string * ParityHarness.table) list =
    let
      val rawCsvRel = V5.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv
      val noDrop = V5.select (fn r =>
        case List.nth (r, 4) of
          V5.CStr "Drop if null" => false
        | _ => true) rawCsvRel
      val ordById = V5.orderByCols [("id", true)] noDrop
      val dedupOrd = V5.dropDuplicates ["region", "product", "amount", "note"] ordById
      val filledNote = V5.fillMissingConst "note" (V5.CStr "N/A") dedupOrd
      val cleanRel = V5.fillMissingGroupMean ["product"] "amount" (V5.orderedToRel filledNote)

      (* uc04_describe via V5.describe (keep id column so identical amounts are not deduplicated) *)
      val descRawAmt =
        V5.extend {
          newCols = [("metric", "string")],
          codec = V5.rowCodec [
            ("metric", "string"), ("count", "int"), ("mean", "real"),
            ("std", "real"), ("min", "real"), ("median", "real"), ("max", "real")
          ],
          mapRow = fn r => [
            V5.CStr "amount_raw", List.nth (r, 1), List.nth (r, 2),
            List.nth (r, 3), List.nth (r, 4), List.nth (r, 6), List.nth (r, 8)
          ],
          keys = [["metric"]]
        } (V5.select (fn r => c2s (List.nth (r, 0)) = "amount") (V5.describe rawCsvRel))
      val descCleanAmt =
        V5.extend {
          newCols = [("metric", "string")],
          codec = V5.rowCodec [
            ("metric", "string"), ("count", "int"), ("mean", "real"),
            ("std", "real"), ("min", "real"), ("median", "real"), ("max", "real")
          ],
          mapRow = fn r => [
            V5.CStr "amount_clean", List.nth (r, 1), List.nth (r, 2),
            List.nth (r, 3), List.nth (r, 4), List.nth (r, 6), List.nth (r, 8)
          ],
          keys = [["metric"]]
        } (V5.select (fn r => c2s (List.nth (r, 0)) = "amount") (V5.describe cleanRel))
      val descProj = V5.union (descRawAmt, descCleanAmt)

      (* uc04_pivot & uc04_melt *)
      val pivCodec : UcData.uc4_pivot_row V5.codec = {
        columns = [("region", "string"), ("product", "string"), ("sales", "real")],
        encode = fn r => [V5.CStr (#region r), V5.CStr (#product r), V5.CReal (#sales r)],
        decode = fn [a, b, c] => {region = c2s a, product = c2s b, sales = c2r c}
                  | _ => raise Fail "UcV5: bad uc4_pivot_row"
      }
      val pivInput = V5.fromList {codec = pivCodec, keys = [["region", "product"]], nanPolicy = V5.TotalOrder}
        UcData.uc4StaticPivotRows
      val pivoted = V5.pivot {
        index = ["region"],
        pivotCol = "product",
        valueCol = "sales",
        pivotVals = SOME [V5.CStr "Laptop", V5.CStr "Phone", V5.CStr "Tablet"],
        agg = hd,
        fill = V5.CReal 0.0
      } pivInput
      val melted = V5.melt {
        idCols = ["region"],
        valueCols = ["Laptop", "Phone", "Tablet"],
        varName = "product",
        valueName = "sales"
      } pivoted

      (* uc04_explode *)
      val nestedCodec : UcData.uc4_nested_row V5.codec = {
        columns = [("itemId", "int"), ("title", "string"), ("tags", "list")],
        encode = fn r => [i2c (#itemId r), V5.CStr (#title r),
                          V5.CList (List.map V5.CStr (#tags r))],
        decode = fn [a, b, V5.CList ts] =>
                      {itemId = c2i a, title = c2s b, tags = List.map c2s ts}
                  | _ => raise Fail "UcV5: bad uc4_nested_row"
      }
      val nestedRel = V5.fromList {codec = nestedCodec, keys = [["itemId"]], nanPolicy = V5.TotalOrder}
        UcData.uc4NestedTagRows
      val exploded = V5.rename [("tags", "tag")]
        (V5.projectCols ["itemId", "tags"] (V5.explode "tags" nestedRel))
    in
      [
        makeTable (UcContract.uc04Etl, cleanRel),
        makeTable (UcContract.uc04Describe, descProj),
        makeTable (UcContract.uc04Pivot, pivoted),
        makeTable (UcContract.uc04Melt, melted),
        makeTable (UcContract.uc04Explode, exploded)
      ]
    end

  (* ================================================================ *)
  (* UC5: Financial & Calendar Time Series                            *)
  (* ================================================================ *)

  fun runUc5 () : (string * ParityHarness.table) list =
    let
      val quoteCodec : UcData.uc5_quote V5.codec = {
        columns = [("quoteId", "int"), ("symbol", "string"), ("tsMs", "int"),
                   ("bidPx", "real"), ("askPx", "real")],
        encode = fn q => [i2c (#quoteId q), V5.CStr (#symbol q), i2c (#tsMs q),
                          V5.CReal (#bidPx q), V5.CReal (#askPx q)],
        decode = fn [a, b, c, d, e] =>
                      {quoteId = c2i a, symbol = c2s b, tsMs = c2i c,
                       bidPx = c2r d, askPx = c2r e}
                  | _ => raise Fail "UcV5: bad uc5_quote"
      }
      val tradeCodec : UcData.uc5_trade V5.codec = {
        columns = [("tradeId", "int"), ("symbol", "string"), ("tsMs", "int"),
                   ("tradePx", "real"), ("qty", "int")],
        encode = fn t => [i2c (#tradeId t), V5.CStr (#symbol t), i2c (#tsMs t),
                          V5.CReal (#tradePx t), i2c (#qty t)],
        decode = fn [a, b, c, d, e] =>
                      {tradeId = c2i a, symbol = c2s b, tsMs = c2i c,
                       tradePx = c2r d, qty = c2i e}
                  | _ => raise Fail "UcV5: bad uc5_trade"
      }
      val quotesOrd = V5.orderBy (fn (a, b) =>
        case String.compare (#symbol a, #symbol b) of
          EQUAL => Int.compare (#tsMs a, #tsMs b)
        | ord => ord)
        (V5.fromList {codec = quoteCodec, keys = [["quoteId"]], nanPolicy = V5.TotalOrder} UcData.uc5Quotes)
      val tradesOrd = V5.orderBy (fn (a, b) =>
        case String.compare (#symbol a, #symbol b) of
          EQUAL => Int.compare (#tradeId a, #tradeId b)
        | ord => ord)
        (V5.fromList {codec = tradeCodec, keys = [["tradeId"]], nanPolicy = V5.TotalOrder} UcData.uc5Trades)

      val asofOrd = V5.asofJoin {
        by = (fn t => [V5.CStr (#symbol t)], fn q => [V5.CStr (#symbol q)]),
        key = (fn t => Real.fromInt (#tsMs t), fn q => Real.fromInt (#tsMs q)),
        dir = V5.AsofBackward,
        tol = SOME (Real.fromInt UcData.uc5AsofToleranceMs),
        codec = V5.rowCodec [("tradeId", "int"), ("symbol", "string"), ("tsMs", "int"),
                             ("tradePx", "real"), ("bidPx", "real")],
        combine = fn (t, qOpt) => [
          i2c (#tradeId t),
          V5.CStr (#symbol t),
          i2c (#tsMs t),
          V5.CReal (#tradePx t),
          case qOpt of SOME q => V5.CReal (#bidPx q) | NONE => V5.CNull
        ],
        keys = [["tradeId"]]
      } (tradesOrd, quotesOrd)

      (* uc05_ohlcv *)
      val barCodec : UcData.uc5_tick_bar V5.codec = {
        columns = [("symbol", "string"), ("date", "date"), ("seq", "int"),
                   ("price", "real"), ("volume", "real")],
        encode = fn b => [V5.CStr (#symbol b), V5.CDate (CivilDate.toRataDie (#date b)),
                          i2c (#seq b), V5.CReal (#price b), V5.CReal (#volume b)],
        decode = fn [a, b, c, d, e] =>
                      {symbol = c2s a, date = CivilDate.fromRataDie (c2d b),
                       seq = c2i c, price = c2r d, volume = c2r e}
                  | _ => raise Fail "UcV5: bad uc5_tick_bar"
      }
      val barsRel = V5.fromList {codec = barCodec, keys = [["symbol", "date", "seq"]], nanPolicy = V5.TotalOrder}
        UcData.uc5IntradayBars
      val barsSortedOrd = V5.orderBy (fn (a, b) =>
        case String.compare (#symbol a, #symbol b) of
          EQUAL =>
            (case CivilDate.compare (#date a, #date b) of
               EQUAL => Int.compare (#seq a, #seq b)
             | ord => ord)
        | ord => ord) barsRel
      val ohlcvRel = V5.groupBy {
        by = ["symbol", "date"],
        codec = V5.rowCodec [("symbol", "string"), ("date", "date"),
                             ("open", "real"), ("high", "real"), ("low", "real"),
                             ("close", "real"), ("volume", "real")],
        agg = fn ([symCell, dateCell], grp) =>
          let
            val sorted = ListSort.sort (fn (a, b) => Int.compare (#seq a, #seq b)) grp
            val openPx = #price (hd sorted)
            val closePx = #price (List.last sorted)
            val hiPx = List.foldl (fn (b, m) => Real.max (#price b, m)) openPx sorted
            val loPx = List.foldl (fn (b, m) => Real.min (#price b, m)) openPx sorted
            val volSum = List.foldl (fn (b, s) => s + #volume b) 0.0 sorted
          in
            [symCell, dateCell, V5.CReal openPx, V5.CReal hiPx,
             V5.CReal loPx, V5.CReal closePx, V5.CReal volSum]
          end
          | _ => raise Fail "UcV5: bad ohlcv group key",
        keys = [["symbol", "date"]]
      } (V5.orderedToRel barsSortedOrd)
      val ohlcvOrd = V5.orderByCols [("symbol", true), ("date", true)] ohlcvRel

      (* uc05_window *)
      val win1 = V5.window {
        partitionBy = ["symbol"],
        orderBy = [("date", true)],
        specs = [
          ("rn", V5.WinRowNumber),
          ("prevClose", V5.WinLag {col = "close", offset = 1, default = V5.CNull}),
          ("sma20", V5.WinRollingCount {col = "close", window = 20, stat = "mean"}),
          ("vol20", V5.WinRollingCount {col = "close", window = 20, stat = "std"}),
          ("cummax", V5.WinCumMax "close")
        ]
      } ohlcvOrd
      val win2 = V5.window {
        partitionBy = ["symbol"],
        orderBy = [("close", false)],
        specs = [("rank", V5.WinRank "close")]
      } win1
      val winSortedRel = V5.orderedToRel win2
      (* Columns of win2:
         0:symbol, 1:date, 2:open, 3:high, 4:low, 5:close, 6:volume,
         7:rn, 8:prevClose, 9:sma20, 10:vol20, 11:cummax, 12:rank *)
      val winFiltered = V5.select (fn r => c2i (List.nth (r, 7)) >= 20) winSortedRel
      val winProjected = V5.project {
        cols = ["symbol", "date", "close", "prevClose", "sma20", "vol20", "cummax", "rank"],
        codec = V5.rowCodec [
          ("symbol", "string"), ("date", "date"), ("close", "real"),
          ("prevClose", "real"), ("ret", "real"),
          ("sma20", "real"), ("vol20", "real"),
          ("drawdown", "real"), ("rank", "int")
        ],
        mapRow = fn r =>
          let
            val sym = List.nth (r, 0)
            val dt = List.nth (r, 1)
            val cls = c2r (List.nth (r, 5))
            val prevC = c2r (List.nth (r, 8))
            val ret = (cls - prevC) / prevC
            val sma = List.nth (r, 9)
            val vol = List.nth (r, 10)
            val cm = c2r (List.nth (r, 11))
            val dd = (cls - cm) / cm
            val rk = List.nth (r, 12)
          in
            [sym, dt, V5.CReal cls, V5.CReal prevC, V5.CReal ret,
             sma, vol, V5.CReal dd, rk]
          end,
        keys = [["symbol", "date"]]
      } winFiltered
      val uc05WindowOrd = V5.orderByCols [("symbol", true), ("date", true)] winProjected

      (* Render AAPL chart to experiments/relation/usecases/out/uc5_v5.svg *)
      val aaplOhlcv = List.filter (fn r => c2s (List.nth (r, 0)) = "AAPL") (V5.orderedToList ohlcvOrd)
      val aaplWin = List.filter (fn r => c2s (List.nth (r, 0)) = "AAPL") (V5.orderedToList uc05WindowOrd)
      val chartDates = List.map (fn r => CivilDate.fromRataDie (c2d (List.nth (r, 1)))) aaplOhlcv
      val chartCloses = List.map (fn r => c2r (List.nth (r, 5))) aaplOhlcv
      val chartSma20 = List.map (fn r => c2r (List.nth (r, 5))) aaplWin
      val chartVol20 = List.map (fn r => c2r (List.nth (r, 6))) aaplWin
      val _ = UcData.renderUc5Chart "experiments/relation/usecases/out/uc5_v5.svg" {
        dates = chartDates,
        closes = chartCloses,
        sma20 = chartSma20,
        vol20 = chartVol20
      }
    in
      [
        makeOrderedTable (UcContract.uc05Asof, asofOrd),
        makeOrderedTable (UcContract.uc05Ohlcv, ohlcvOrd),
        makeOrderedTable (UcContract.uc05Window, uc05WindowOrd)
      ]
    end

  (* ================================================================ *)
  (* UC6: Cyclic Multi-Way Graph Patterns (Lftj.wcoj) & Datalog       *)
  (* ================================================================ *)

  fun runUc6 () : (string * ParityHarness.table) list =
    let
      val eTrie = Lftj.fromPairs OrdHash.int ("u", "v")
        (List.map (fn e => (#src e, #dst e)) UcData.uc6GraphEdges)

      (* uc06_triangles via Lftj.wcoj *)
      val rawTri = Lftj.wcoj {
        vars = ["x", "y", "z"],
        atoms = [
          Lftj.atom (eTrie, ["x", "y"]),
          Lftj.atom (eTrie, ["y", "z"]),
          Lftj.atom (eTrie, ["z", "x"])
        ]
      }
      val triRows = List.mapPartial (fn v =>
        let
          val x = Vector.sub (v, 0)
          val y = Vector.sub (v, 1)
          val z = Vector.sub (v, 2)
        in
          if x < y andalso y < z then SOME [i2c x, i2c y, i2c z] else NONE
        end) (TrieRel.toVectors rawTri)
      val triRel = V5.fromRows {
        columns = [("x", "int"), ("y", "int"), ("z", "int")],
        keys = [],
        nanPolicy = V5.TotalOrder
      } triRows

      (* uc06_4cliques via Lftj.wcoj *)
      val rawC4 = Lftj.wcoj {
        vars = ["a", "b", "c", "d"],
        atoms = [
          Lftj.atom (eTrie, ["a", "b"]),
          Lftj.atom (eTrie, ["a", "c"]),
          Lftj.atom (eTrie, ["a", "d"]),
          Lftj.atom (eTrie, ["b", "c"]),
          Lftj.atom (eTrie, ["b", "d"]),
          Lftj.atom (eTrie, ["c", "d"])
        ]
      }
      val c4Rows = List.mapPartial (fn v =>
        let
          val a = Vector.sub (v, 0)
          val b = Vector.sub (v, 1)
          val c = Vector.sub (v, 2)
          val d = Vector.sub (v, 3)
        in
          if a < b andalso b < c andalso c < d then SOME [i2c a, i2c b, i2c c, i2c d]
          else NONE
        end) (TrieRel.toVectors rawC4)
      val c4Rel = V5.fromRows {
        columns = [("a", "int"), ("b", "int"), ("c", "int"), ("d", "int")],
        keys = [],
        nanPolicy = V5.TotalOrder
      } c4Rows

      (* uc06_diamonds via Lftj.wcoj *)
      val rawDiam = Lftj.wcoj {
        vars = ["a", "b", "c", "d"],
        atoms = [
          Lftj.atom (eTrie, ["a", "b"]),
          Lftj.atom (eTrie, ["a", "c"]),
          Lftj.atom (eTrie, ["b", "d"]),
          Lftj.atom (eTrie, ["c", "d"])
        ]
      }
      val diamRows = List.mapPartial (fn v =>
        let
          val a = Vector.sub (v, 0)
          val b = Vector.sub (v, 1)
          val c = Vector.sub (v, 2)
          val d = Vector.sub (v, 3)
        in
          if b < c andalso a <> d andalso a <> b andalso a <> c
             andalso b <> d andalso c <> d then
            SOME [i2c a, i2c b, i2c c, i2c d]
          else NONE
        end) (TrieRel.toVectors rawDiam)
      val diamRel = V5.fromRows {
        columns = [("a", "int"), ("b", "int"), ("c", "int"), ("d", "int")],
        keys = [],
        nanPolicy = V5.TotalOrder
      } diamRows

      (* uc06_reach via Datalog.evalSemiNaive *)
      val bomTrie = Lftj.fromPairs OrdHash.int ("parent", "child")
        (List.map (fn e => (#parent e, #child e)) UcData.uc6BomEdges)
      val reachProg : int Datalog.program = {
        edbs = [("bom", bomTrie)],
        idbSchemas = [("reach", [("src", OrdHash.int), ("dst", OrdHash.int)])],
        rules = [
          Datalog.rule {pred = "reach", args = [Datalog.Var "x", Datalog.Var "y"]}
            [{pred = "bom", args = [Datalog.Var "x", Datalog.Var "y"]}],
          Datalog.rule {pred = "reach", args = [Datalog.Var "x", Datalog.Var "z"]}
            [{pred = "reach", args = [Datalog.Var "x", Datalog.Var "y"]},
             {pred = "bom", args = [Datalog.Var "y", Datalog.Var "z"]}]
        ]
      }
      val dlRes = Datalog.evalSemiNaive reachProg
      val reachTrie = Datalog.lookupResult "reach" dlRes
      val reachRows = List.map (fn v => [i2c (Vector.sub (v, 0)), i2c (Vector.sub (v, 1))])
        (TrieRel.toVectors reachTrie)
      val reachRel = V5.fromRows {
        columns = [("src", "int"), ("dst", "int")],
        keys = [],
        nanPolicy = V5.TotalOrder
      } reachRows
    in
      [
        makeTable (UcContract.uc06Triangles, triRel),
        makeTable (UcContract.uc06Cliques4, c4Rel),
        makeTable (UcContract.uc06Diamonds, diamRel),
        makeTable (UcContract.uc06Reach, reachRel)
      ]
    end

  (* ================================================================ *)
  (* UC7: Streaming Incremental View Maintenance                      *)
  (* ================================================================ *)

  fun runUc7 () : (string * ParityHarness.table) list =
    let
      val custCodec : UcData.uc7_customer V5.codec = {
        columns = [("custId", "int"), ("segment", "string"), ("region", "string"), ("active", "bool")],
        encode = fn c => [i2c (#custId c), V5.CStr (#segment c),
                          V5.CStr (#region c), V5.CBool (#active c)],
        decode = fn [a, b, c, d] =>
                      {custId = c2i a, segment = c2s b, region = c2s c, active = c2b d}
                  | _ => raise Fail "UcV5: bad uc7_customer"
      }
      val ordCodec : UcData.uc7_order V5.codec = {
        columns = [("orderId", "int"), ("custId", "int"), ("amount", "real"), ("priority", "int")],
        encode = fn o1 => [i2c (#orderId o1), i2c (#custId o1),
                           V5.CReal (#amount o1), i2c (#priority o1)],
        decode = fn [a, b, c, d] =>
                      {orderId = c2i a, custId = c2i b, amount = c2r c, priority = c2i d}
                  | _ => raise Fail "UcV5: bad uc7_order"
      }
      val segAggCodec : (string * int * real) V5.codec = {
        columns = [("segment", "string"), ("orderCount", "int"), ("totalAmount", "real")],
        encode = fn (s, cnt, tot) => [V5.CStr s, i2c cnt, V5.CReal tot],
        decode = fn [a, b, c] => (c2s a, c2i b, c2r c)
                  | _ => raise Fail "UcV5: bad segAgg"
      }

      val activeCusts = V5.select (fn c => #active c)
        (V5.fromList {codec = custCodec, keys = [["custId"]], nanPolicy = V5.TotalOrder} UcData.uc7Customers)
      val baseOrders = V5.select (fn o1 => #priority o1 <= 2)
        (V5.fromList {codec = ordCodec, keys = [["orderId"]], nanPolicy = V5.TotalOrder} UcData.uc7Orders)
      val baseJoined = V5.equijoin {
        leftCols = ["custId"], rightCols = ["custId"],
        codec = V5.rowCodec [("orderId", "int"), ("segment", "string"), ("amount", "real")],
        combine = fn (o1, c) => [i2c (#orderId o1), V5.CStr (#segment c), V5.CReal (#amount o1)],
        keys = [["orderId"]]
      } (baseOrders, activeCusts)

      val initAggRows = V5.groupByAggs ["segment"]
        [("orderCount", V5.AggCount), ("totalAmount", V5.AggSum "amount")] baseJoined
      val initAggRel = V5.fromList {codec = segAggCodec, keys = [["segment"]], nanPolicy = V5.TotalOrder}
        (List.map (fn r => (c2s (List.nth (r, 0)), c2i (List.nth (r, 1)), c2r (List.nth (r, 2))))
          (V5.toRows initAggRows))

      fun totalStats (aggRel : (string * int * real) V5.rel) : int * real =
        List.foldl (fn ((_, cnt, amt), (cAcc, aAcc)) => (cAcc + cnt, aAcc + amt))
          (0, 0.0) (V5.toList aggRel)

      val (c0, s0) = totalStats initAggRel

      fun stepBatch (b : UcData.uc7_batch, (curAgg, histRev)) =
        let
          val insOrds = List.mapPartial (fn d =>
            if #sign d = 1 andalso #priority (#order d) <= 2 then SOME (#order d) else NONE)
            (#orderDeltas b)
          val delOrds = List.mapPartial (fn d =>
            if #sign d = ~1 andalso #priority (#order d) <= 2 then SOME (#order d) else NONE)
            (#orderDeltas b)
          val insRel = V5.fromList {codec = ordCodec, keys = [["orderId"]], nanPolicy = V5.TotalOrder} insOrds
          val delRel = V5.fromList {codec = ordCodec, keys = [["orderId"]], nanPolicy = V5.TotalOrder} delOrds
          val insJoin = V5.equijoin {
            leftCols = ["custId"], rightCols = ["custId"],
            codec = V5.rowCodec [("orderId", "int"), ("segment", "string"), ("amount", "real")],
            combine = fn (o1, c) => [i2c (#orderId o1), V5.CStr (#segment c), V5.CReal (#amount o1)],
            keys = [["orderId"]]
          } (insRel, activeCusts)
          val delJoin = V5.equijoin {
            leftCols = ["custId"], rightCols = ["custId"],
            codec = V5.rowCodec [("orderId", "int"), ("segment", "string"), ("amount", "real")],
            combine = fn (o1, c) => [i2c (#orderId o1), V5.CStr (#segment c), V5.CReal (#amount o1)],
            keys = [["orderId"]]
          } (delRel, activeCusts)
          fun applySigned (sign : int, row, rel) =
            let
              val seg = c2s (List.nth (row, 1))
              val amt = c2r (List.nth (row, 2))
            in
              V5.insertWith (fn ((s, cOld, aOld), (_, cDelta, aDelta)) =>
                (s, cOld + cDelta, aOld + aDelta))
                (seg, sign, Real.fromInt sign * amt) rel
            end
          val afterIns = List.foldl (fn (r, acc) => applySigned (1, r, acc)) curAgg (V5.toRows insJoin)
          val afterDel = List.foldl (fn (r, acc) => applySigned (~1, r, acc)) afterIns (V5.toRows delJoin)
          val cleaned = V5.select (fn (_, cnt, _) => cnt > 0) afterDel
          val (cb, sb) = totalStats cleaned
        in
          (cleaned, [i2c (#batchId b), i2c cb, V5.CReal sb] :: histRev)
        end

      val (finalAgg, histRev) = List.foldl stepBatch (initAggRel, [[i2c 0, i2c c0, V5.CReal s0]])
        UcData.uc7Batches
      val histOrd = V5.orderedFromList {
        codec = V5.rowCodec [("batchId", "int"), ("rowCount", "int"), ("totalSum", "real")],
        keys = [["batchId"]],
        nanPolicy = V5.TotalOrder
      } (List.rev histRev)
    in
      [
        makeTable (UcContract.uc07Ivm, finalAgg),
        makeOrderedTable (UcContract.uc07History, histOrd)
      ]
    end

  (* ================================================================ *)
  (* UC8: Arbitrary SML '97 Domain Columns                            *)
  (* ================================================================ *)

  fun runUc8 () : (string * ParityHarness.table) list =
    let
      val ratingTy = V5.mkCustomTy "credit_rating" UcData.creditRatingOrdHash
      val ratTy = V5.mkCustomTy "Rational" OrdHash.rational
      val dateTy = V5.mkCustomTy "CivilDate" OrdHash.civilDate
      val termTy = V5.mkCustomTy "Term" UcData.termOrdHash
      val infTy = V5.mkOpaqueTy "RealInf" UcData.showRealInf
      val ballTy = V5.mkOpaqueTy "RealBall" UcData.showRealBall

      val instCodec : UcData.uc8_instrument V5.codec = {
        columns = [("instId", "int"), ("rating", "rating"), ("weight", "rational"),
                   ("spreadInf", "realinf"), ("spreadBall", "realball"),
                   ("maturity", "date"), ("ruleTerm", "term")],
        encode = fn x => [
          i2c (#instId x),
          (#wrap ratingTy) (#rating x),
          (#wrap ratTy) (#weight x),
          (#wrap infTy) (#spreadInf x),
          (#wrap ballTy) (#spreadBall x),
          (#wrap dateTy) (#maturity x),
          (#wrap termTy) (#ruleTerm x)
        ],
        decode = fn [a, b, c, d, e, f, g] => {
          instId = c2i a,
          rating = (#unwrap ratingTy) b,
          weight = (#unwrap ratTy) c,
          spreadInf = (#unwrap infTy) d,
          spreadBall = (#unwrap ballTy) e,
          maturity = (#unwrap dateTy) f,
          ruleTerm = (#unwrap termTy) g
        } | _ => raise Fail "UcV5: bad uc8_instrument"
      }
      val metaCodec : UcData.uc8_rating_meta V5.codec = {
        columns = [("rating", "rating"), ("maxRiskWeight", "rational"), ("investmentGrade", "bool")],
        encode = fn m => [
          (#wrap ratingTy) (#rating m),
          (#wrap ratTy) (#maxRiskWeight m),
          V5.CBool (#investmentGrade m)
        ],
        decode = fn [a, b, c] => {
          rating = (#unwrap ratingTy) a,
          maxRiskWeight = (#unwrap ratTy) b,
          investmentGrade = c2b c
        } | _ => raise Fail "UcV5: bad uc8_rating_meta"
      }
      val instRel = V5.fromList {codec = instCodec, keys = [["instId"]], nanPolicy = V5.TotalOrder}
        UcData.uc8Instruments
      val metaRel = V5.fromList {codec = metaCodec, keys = [["rating"]], nanPolicy = V5.TotalOrder}
        UcData.uc8RatingMeta

      val threshold = Rational.make (IntInf.fromInt 1, IntInf.fromInt 5)
      val filteredInst = V5.select (fn x => Rational.> (#weight x, threshold)) instRel
      val joined = V5.equijoin {
        leftCols = ["rating"], rightCols = ["rating"],
        codec = V5.rowCodec [
          ("instId", "int"), ("rating", "string"), ("weight", "string"),
          ("spreadBall", "real"), ("maturity", "date"),
          ("termStr", "string"), ("investmentGrade", "bool")
        ],
        combine = fn (x, m) => [
          i2c (#instId x),
          V5.CStr (UcData.creditRatingToString (#rating x)),
          V5.CStr (Rational.toString (#weight x)),
          V5.CReal (RealBall.toReal (#spreadBall x)),
          V5.CDate (CivilDate.toRataDie (#maturity x)),
          V5.CStr (UcData.showTerm (#ruleTerm x)),
          V5.CBool (#investmentGrade m)
        ],
        keys = [["instId"]]
      } (filteredInst, metaRel)
      val ordered = V5.orderByCols [("instId", true)] joined
    in
      [makeOrderedTable (UcContract.uc08Domains, ordered)]
    end

  (* ================================================================ *)
  (* UC10: FD Preservation & BCNF/3NF Pipeline                        *)
  (* ================================================================ *)

  fun runUc10 () : (string * ParityHarness.table) list =
    let
      val univ = FdSet.setFromList UcData.uc10Attrs
      val c1 = FdSet.setEqual (
        FdSet.closure (UcData.uc10TargetFds, FdSet.setFromList ["zip"]),
        FdSet.setFromList ["zip", "city", "state"]
      )
      val keepAttrs = FdSet.setFromList ["zip", "city", "dept", "empId", "salary", "course", "room", "slot"]
      val projFds = FdSet.propagateProject {universe = univ, keep = keepAttrs, fds = UcData.uc10TargetFds}
      val candKeys = FdSet.candidateKeys {universe = keepAttrs, fds = projFds, maxKeys = 16}
      val expKey = FdSet.setFromList ["zip", "dept", "empId", "course", "room"]
      val c2 = List.exists (fn k => FdSet.setEqual (k, expKey)) candKeys
      val c3 = not (FdSet.isBcnf {universe = univ, fds = UcData.uc10TargetFds})
      val zipUniv = FdSet.setFromList ["zip", "city", "state"]
      val zipFds = FdSet.propagateProject {universe = univ, keep = zipUniv, fds = UcData.uc10TargetFds}
      val c4 = FdSet.isBcnf {universe = zipUniv, fds = zipFds}
      val c5 = not (Option.isSome (FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr}
        UcData.uc10ValidRows))
      val c6 = Option.isSome (FdSet.verifyOnRows {fds = UcData.uc10TargetFds, get = UcData.uc10GetAttr}
        UcData.uc10ViolatingRows)

      val fdRel = V5.fromRows {
        columns = [("checkName", "string"), ("passed", "bool"), ("detail", "string")],
        keys = [["checkName"]],
        nanPolicy = V5.TotalOrder
      } [
        [V5.CStr "closure_zip", V5.CBool c1, V5.CStr "ok"],
        [V5.CStr "project_key_synth", V5.CBool c2, V5.CStr "ok"],
        [V5.CStr "bcnf_full_false", V5.CBool c3, V5.CStr "ok"],
        [V5.CStr "bcnf_zip_true", V5.CBool c4, V5.CStr "ok"],
        [V5.CStr "verify_valid_none", V5.CBool c5, V5.CStr "ok"],
        [V5.CStr "verify_violating_some", V5.CBool c6, V5.CStr "ok"]
      ]

      val uc10Codec : UcData.uc10_row V5.codec = {
        columns = [
          ("zip", "string"), ("city", "string"), ("state", "string"),
          ("dept", "string"), ("empId", "int"), ("salary", "real"),
          ("course", "string"), ("room", "string"), ("slot", "string")
        ],
        encode = fn r => [
          V5.CStr (#zip r), V5.CStr (#city r), V5.CStr (#state r),
          V5.CStr (#dept r), i2c (#empId r), V5.CReal (#salary r),
          V5.CStr (#course r), V5.CStr (#room r), V5.CStr (#slot r)
        ],
        decode = fn [a, b, c, d, e, f, g, h, i] => {
          zip = c2s a, city = c2s b, state = c2s c,
          dept = c2s d, empId = c2i e, salary = c2r f,
          course = c2s g, room = c2s h, slot = c2s i
        } | _ => raise Fail "UcV5: bad uc10_row"
      }
      val fullRel = V5.fromList {codec = uc10Codec, keys = [], nanPolicy = V5.TotalOrder}
        UcData.uc10ValidRows
      val bcnfRel = V5.projectCols ["zip", "city", "state", "dept", "empId", "salary"] fullRel
    in
      [
        makeTable (UcContract.uc10Fd, fdRel),
        makeTable (UcContract.uc10Bcnf, bcnfRel)
      ]
    end

  (* ================================================================ *)
  (* UC12a & UC12b: SQLite Round-Trip & Database Pushdown Telemetry   *)
  (* ================================================================ *)

  fun runUc12 () : (string * ParityHarness.table) list * UcContract.pushdown_telemetry list =
    let
      (* UC12a *)
      val uc12aCodec : UcData.uc12a_row V5.codec = {
        columns = [("id", "int"), ("bucket", "int"), ("code", "string"), ("valReal", "real")],
        encode = fn r => [i2c (#id r), i2c (#bucket r), V5.CStr (#code r), V5.CReal (#valReal r)],
        decode = fn [a, b, c, d] => {id = c2i a, bucket = c2i b, code = c2s c, valReal = c2r d}
                  | _ => raise Fail "UcV5: bad uc12a_row"
      }
      val src12a = V5.fromList {codec = uc12aCodec, keys = [["id"]], nanPolicy = V5.TotalOrder}
        (UcData.uc12aDataset 20000)
      val loaded12a = Sqlite.withMemory (fn db =>
        (V5.toSqliteTable db {table = "uc12a", dropIfExists = true} src12a;
         V5.fromSqliteTable db "uc12a"))
      val even12a = V5.select (fn r => c2i (List.nth (r, 0)) mod 2 = 0) loaded12a
      val grp12a = V5.groupByAggs ["bucket"]
        [("rowCount", V5.AggCount), ("totalVal", V5.AggSum "valReal")] even12a

      (* UC12b *)
      val dbPath = "/tmp/rune_uc12b_v5.sqlite"
      val info = UcData.buildUc12bDb dbPath
      val totalDbRows = #nFacts info + #nDims info

      fun runPushdownQuery (isHybrid : bool) : V5.row V5.ordered * int =
        let
          val cnt = SqliteBridge.newCounter ()
          val (factsRel, dimsRel) = Sqlite.withDb dbPath (fn db =>
            (V5.fromSqliteQueryCounted cnt (db, "SELECT * FROM facts", []),
             V5.fromSqliteQueryCounted cnt (db, "SELECT * FROM dims", [])))
          val fetched = SqliteBridge.fetchedRows cnt
          (* dims: 0:dim_id, 1:region, 2:dim_cat, 3:weight *)
          val dimsHw = V5.select (fn r => c2s (List.nth (r, 2)) = "Hardware") dimsRel
          (* facts: 0:fact_id, 1:dim_id, 2:amount, 3:qty, 4:tag *)
          val factsFilt = V5.select (fn r =>
            let
              val amt = c2r (List.nth (r, 2))
              val tag = c2s (List.nth (r, 4))
            in
              amt > 50.0 andalso
              (not isHybrid orelse (tag = "A" orelse Real.round amt mod 3 = 0))
            end) factsRel
          val joined = V5.equijoin {
            leftCols = ["dim_id"], rightCols = ["dim_id"],
            codec = V5.rowCodec [("fact_id", "int"), ("region", "string"), ("weightedAmt", "real")],
            combine = fn (fRow, dRow) =>
              [List.nth (fRow, 0),
               List.nth (dRow, 1),
               V5.CReal (c2r (List.nth (fRow, 2)) * c2r (List.nth (dRow, 3)))],
            keys = [["fact_id"]]
          } (factsFilt, dimsHw)
          val grouped = V5.groupByAggs ["region"]
            [("n_facts", V5.AggCount), ("total_amt", V5.AggSum "weightedAmt")] joined
          val top10 = V5.head 10 (V5.orderByCols [("total_amt", false), ("region", true)] grouped)
        in
          (top10, fetched)
        end

      val (pushOrd, pushFetched) = runPushdownQuery false
      val (hybOrd, hybFetched) = runPushdownQuery true
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())

      val telePush : UcContract.pushdown_telemetry = {
        variant = variantName,
        workload = UcContract.uc12bPushdown,
        totalDbRows = totalDbRows,
        fetchedRows = pushFetched,
        pushedDown = false,
        notes = "Eager V5.fromSqliteQueryCounted materializes facts (100000) + dims (500) into TrieRel before SML select/equijoin/groupByAggs/head"
      }
      val teleHyb : UcContract.pushdown_telemetry = {
        variant = variantName,
        workload = UcContract.uc12bHybrid,
        totalDbRows = totalDbRows,
        fetchedRows = hybFetched,
        pushedDown = false,
        notes = "Eager V5.fromSqliteQueryCounted materializes facts (100000) + dims (500) before SML filter+UDF/equijoin/groupByAggs/head"
      }
    in
      (
        [
          makeTable (UcContract.uc12aRoundtrip, grp12a),
          makeOrderedTable (UcContract.uc12bPushdown, pushOrd),
          makeOrderedTable (UcContract.uc12bHybrid, hybOrd)
        ],
        [telePush, teleHyb]
      )
    end

  fun report () : UcContract.variant_report =
    let
      val tUc1 = runUc1 ()
      val tUc2 = runUc2 ()
      val tUc3 = runUc3 ()
      val tUc4 = runUc4 ()
      val tUc5 = runUc5 ()
      val tUc6 = runUc6 ()
      val tUc7 = runUc7 ()
      val tUc8 = runUc8 ()
      val tUc10 = runUc10 ()
      val (tUc12, pushdowns) = runUc12 ()
      val allTables =
        tUc1 @ tUc2 @ tUc3 @ tUc4 @ tUc5 @ tUc6 @ tUc7 @ tUc8 @ tUc10 @ tUc12
    in
      {
        result = {variant = variantName, tables = allTables},
        skipped = [],
        pushdowns = pushdowns
      }
    end

  fun run () : ParityHarness.table list =
    List.map #2 (#tables (#result (report ())))
end
